<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import { FIELD_HOUSE_SCALE, FIELD_HOUSE_X, groundY, litByCpu } from './life'
import { reduceMotion } from './recurring'
import { mixHex } from './scene'
import {
  BOX,
  CITY_STATION_X,
  LAKE_SHORE,
  LAKE_HILL_PATHS,
  LAKE_HILL_POINTS,
  SEA_HORIZON,
  makeCity,
  makeFireflies,
  mountainShadePath,
  silhouettes,
  smoothLine,
  waveBand,
  type Landscape,
} from './landscapes'
import SkyPlane from './SkyPlane.vue'
import MusicNotes from './MusicNotes.vue'
import { XMAS_BULBS, CARNIVAL_COLORS, type Festive } from './holidays'
import FireworkGlints from './FireworkGlints.vue'
import XmasTree from './XmasTree.vue'
import { musicSpots } from './music'

export interface StarGlint {
  x: number
  y: number
  /** Largura do traço de luz na água. */
  w: number
  opacity: number
  color: string
}

export interface Reflection {
  /** Posição horizontal do sol ou da lua, de 0 a 1. */
  x: number
  color: string
  /** 0 a 1. */
  strength: number
  /** Reflexo da lua (à noite): com luar forte, abre o caminho de luz prateado na água. */
  moon?: boolean
}

const props = defineProps<{
  landscape: Landscape
  /** Música tocando no Mac: na cidade, notas saem da janela mais alta de alguns prédios. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
  /** Luar de 0 a 1 (lua cheia no alto): clareia a água à noite. */
  moonlight?: number
  /** Reflexo das estrelas e planetas mais brilhantes na água (Mar e Lago), em coordenadas da caixa. */
  starGlints?: StarGlint[]
  colors: readonly [string, string, string]
  /** 0 de dia, 1 com a noite fechada (janelas acesas, vagalumes, avião). */
  night: number
  reflection: Reflection | null
  paused: boolean
  width: number
  height: number
  often?: boolean
  /** Uso da CPU (%): na cidade, mais uso, mais janelas acesas. Null segue o sorteio fixo. */
  cpu?: number | null
  /** Quantos vagalumes no campo (muda com a estação). */
  fireflyCount?: number
  /** Chão coberto: neve (clima) ou geada. */
  cover?: 'snow' | 'frost' | null
  /** Chovendo ou nevando: avião diurno com rastro não aparece. */
  wet?: boolean
  /** Vento (0 a 1): acelera as ondas do mar e aumenta a espuma nas cristas. */
  wind?: number
  /** Estação do ano (usada para tom da água/neve do lago). */
  season?: 'spring' | 'summer' | 'autumn' | 'winter'
  rareEvent?: RareEventTrigger | null
}>()

const emit = defineEmits<{ callTrain: []; callBullet: []; callMetro: []; callFreight: []; touchHouse: [] }>()
defineSlots<{ back?: () => unknown; mid?: () => unknown; front?: () => unknown }>()

const layers = computed(() => silhouettes(props.landscape))
const city = computed(() => (props.landscape === 'city' ? makeCity() : null))
/** Estado manual por prédio ao clicar: 'all' acende o prédio todo, 'off' apaga, ausente segue o normal. */
const buildingOverrides = ref<Record<string, 'all' | 'off'>>({})
/** Pequenos bandos de pássaros que levantam voo quando se clica num telhado. */
const cityFlocks = ref<{ id: number; x: number; y: number; dir: 1 | -1 }[]>([])
let flockCount = 0
const dropFlock = (id: number) => (cityFlocks.value = cityFlocks.value.filter((f) => f.id !== id))

/** Só as janelas que acendem: as sempre apagadas nem são desenhadas, separadas por camada (0, 1, 2). */
const cityWindows = computed(() => {
  const cpu = props.cpu
  const overrides = buildingOverrides.value
  const active =
    city.value?.windows.filter((w) => {
      const mode = overrides[`${w.layer}:${w.blockX}`]
      if (mode === 'all') return true
      if (mode === 'off') return false
      return (cpu == null ? w.lit : litByCpu(w.rank, cpu)) || w.period > 0
    }) ?? []
  return [
    active.filter((w) => w.layer === 0),
    active.filter((w) => w.layer === 1),
    active.filter((w) => w.layer === 2),
  ] as const
})
const cityBeacons = computed(() => [
  city.value?.beacons.filter((b) => b.layer === 0) ?? [],
  city.value?.beacons.filter((b) => b.layer === 1) ?? [],
] as const)
const allFireflies = makeFireflies(40)
// Reativo: trocar a paisagem nos Ajustes vale sem recarregar.
const fireflies = computed(() => (props.landscape === 'hills' ? allFireflies.slice(0, props.fireflyCount ?? 22) : []))

// Interação ao clicar: ondinhas na água do lago; no campo, luzes da casa; na cidade, chama o trem na estação/viaduto ou alterna luzes e levanta pássaros nos prédios.
const ripples = ref<{ id: number; x: number; y: number }[]>([])
let rippleCount = 0
const sx = computed(() => BOX.width / Math.max(1, props.width))
/** Prédios da frente de onde saem notas quando toca música. */
/** Natal na cidade: algumas janelas com pisca-pisca colorido e uma árvore no alto do prédio mais alto da frente. */
/** No Carnaval, mais janelas piscando com as cores da festa. */
const xmasWindows = computed(() => {
  if (!city.value) return []
  const carnaval = props.festive?.carnaval === true
  if (!props.festive?.christmas && !carnaval) return []
  const palette = carnaval ? CARNIVAL_COLORS : XMAS_BULBS
  const every = carnaval ? 3 : 7
  return (cityWindows.value[1] ?? []).filter((_, i) => i % every === (carnaval ? 1 : 3)).map((w, i) => ({ ...w, color: palette[i % palette.length]!, phase: i % 3 }))
})
const xmasTreeSpot = computed(() => {
  if (!props.festive?.christmas || !city.value) return null
  const tops = musicSpots(city.value.windows.filter((w) => w.layer === 2), 12)
  return tops.reduce<{ x: number; y: number } | null>((best, t) => (!best || t.y < best.y ? t : best), null)
})
const cityMusic = computed(() => (city.value ? musicSpots(city.value.windows.filter((w) => w.layer === 2), 4) : []))

function touchLandscape(event: MouseEvent) {
  const box = (event.currentTarget as SVGSVGElement).getBoundingClientRect()
  const w = box.width || props.width || BOX.width
  const h = box.height || BOX.height
  const x = ((event.clientX - box.left) / w) * BOX.width
  const y = ((event.clientY - box.top) / h) * BOX.height

  if (props.landscape === 'lake') {
    if (y < LAKE_SHORE + 4) return
    ripples.value = [...ripples.value.slice(-5), { id: ++rippleCount, x, y }]
    return
  }

  // Campo: clique na casa alterna as luzes (automático → todas acesas → apagadas).
  if (props.landscape === 'field') {
    const ground = groundY('field', 1, FIELD_HOUSE_X) ?? 0
    const half = 22 * FIELD_HOUSE_SCALE * sx.value
    if (Math.abs(x - FIELD_HOUSE_X) <= half && y >= ground - 32 * FIELD_HOUSE_SCALE && y <= ground + 6) emit('touchHouse')
    return
  }

  if (props.landscape === 'station') {
    if (y < 162) emit('callBullet')
    else if (y < 210) emit('callMetro')
    else emit('callFreight')
    return
  }

  if (props.landscape !== 'city' || !city.value) return
  const blocks = city.value.blocks

  // 1) Clique na estação aérea ou num trecho visível do viaduto (y ≈ 181) despacha um trem
  const nearStation = Math.abs(x - CITY_STATION_X) <= 68 * sx.value && y >= 162 && y <= 188
  const blockedByFront = blocks[2].some((b) => x >= b.x && x <= b.x + b.w && y >= b.top)
  const onViaduct = !blockedByFront && y >= 176 && y <= 186
  if (nearStation || onViaduct) {
    emit('callTrain')
    return
  }

  // 2) Clique num prédio (da camada da frente para a de trás): alterna janelas e levanta pássaros do telhado
  for (const layer of [2, 1, 0] as const) {
    const hit = blocks[layer].find((b) => x >= b.x && x <= b.x + b.w && y >= b.top && y <= 248)
    if (hit) {
      const key = `${layer}:${hit.x}`
      const prev = buildingOverrides.value[key]
      const next = { ...buildingOverrides.value }
      if (!prev) next[key] = 'all'
      else if (prev === 'all') next[key] = 'off'
      else delete next[key]
      buildingOverrides.value = next

      cityFlocks.value = [
        ...cityFlocks.value.slice(-4),
        { id: ++flockCount, x, y: hit.top - 1, dir: x < BOX.width / 2 ? 1 : -1 },
      ]
      return
    }
  }
}
const dropRipple = (id: number) => (ripples.value = ripples.value.filter((r) => r.id !== id))

// Mar: um cabo à esquerda no horizonte (encosta com vegetação + falésia rochosa + espuma na costa) e duas faixas de ondas.
const seaCape = `${smoothLine([[0, 112], [110, 100], [240, 124], [360, 146], [430, 150]])} L430 150 L0 150 Z`
const seaCliff =
  'M0 132 L46 125 L82 128 L126 118 L178 124 L224 134 L276 135 L334 143 L386 146 L432 150 L0 150 Z'
const seaCliffShade =
  'M46 125 L66 150 L82 150 L82 128 Z M126 118 L152 150 L186 150 L178 124 Z M224 134 L244 150 L280 150 L276 135 Z M334 143 L356 150 L392 150 L386 146 Z'
const capeGrass = computed(() => mixHex(props.colors[0], props.night > 0.5 ? '#1b2c21' : '#4a6d45', 0.68 - props.night * 0.1))
const capeCliff = computed(() => mixHex(props.colors[1], props.night > 0.5 ? '#2b231e' : '#7d634c', 0.74 - props.night * 0.1))
const capeCliffShadow = computed(() => mixHex(capeCliff.value, '#17110d', 0.38))
const waveMid = waveBand(196, 4, 180)
const waveFront = waveBand(232, 6, 240)
const seaWind = computed(() => Math.min(1, Math.max(0, props.wind ?? 0.15)))
const waveMidDuration = computed(() => `${(115 / (0.65 + seaWind.value * 1.8)).toFixed(1)}s`)
const waveFrontDuration = computed(() => `${(62 / (0.65 + seaWind.value * 1.8)).toFixed(1)}s`)
const waveFoamOpacity = computed(() => (0.07 + seaWind.value * 0.32) * (1 - props.night * 0.45))

// Lago: montanhas com faces na sombra, degradê real de água (distinto das montanhas!) e reflexo espelhado.
const lakeHills = LAKE_HILL_PATHS.map((d) => `${d} L1440 ${LAKE_SHORE} L0 ${LAKE_SHORE} Z`)
const lakeShades = LAKE_HILL_POINTS.map((pts) => mountainShadePath(pts, LAKE_SHORE))
const lakeShadeOpacity = computed(() => 0.18 * (1 - props.night * 0.72))
const lakeWintry = computed(() => props.cover === 'snow' || props.season === 'winter')
const lakeMountainColors = computed(() => {
  const day = 1 - props.night * 0.72
  const tintBack =
    props.season === 'autumn' ? '#6c5a4b' : props.season === 'winter' ? '#5c6f82' : '#4a645a'
  const tintFront =
    props.season === 'autumn' ? '#564234' : props.season === 'winter' ? '#3f5263' : '#2d4b3f'
  return [
    mixHex(props.colors[0], tintBack, 0.48 * day),
    mixHex(props.colors[1], tintFront, 0.56 * day),
  ] as const
})
const lakeWaterColors = computed(() => {
  const day = 1 - props.night
  const refColor = props.reflection?.color ?? '#8ec8e8'
  const surfaceBase =
    props.season === 'winter'
      ? '#7ca8c4'
      : props.season === 'autumn'
        ? '#4c7c94'
        : props.season === 'spring'
          ? '#4ea8b8'
          : '#3c96b2'
  const midBase =
    props.season === 'winter'
      ? '#3d637d'
      : props.season === 'autumn'
        ? '#2a4f66'
        : '#235e78'
  const deepBase = props.season === 'winter' ? '#17293a' : '#11293d'

  // Superfície reflete o tom do céu/sol/lua; bem mais clara e aquática que a montanha encostada na margem
  const topDay = mixHex(surfaceBase, refColor, 0.28)
  // Com luar, a superfície pega um prateado azulado (mais em cima, onde reflete o céu).
  const ml = props.moonlight ?? 0
  const topNight = mixHex(mixHex(props.colors[0], '#1c3352', 0.65), '#7d93bd', ml * 0.42)
  const midNight = mixHex(mixHex(props.colors[1], '#12243d', 0.7), '#4f6690', ml * 0.3)
  const deepNight = mixHex(mixHex(props.colors[2], '#0a1426', 0.72), '#2e4066', ml * 0.2)

  return {
    top: mixHex(topNight, topDay, day),
    mid: mixHex(midNight, midBase, day),
    deep: mixHex(deepNight, deepBase, day),
  }
})
/** Caminho da lua: faixa de luz prateada e suave descendo da linha d'água até perto de quem olha. */
const moonPath = computed(() => {
  const r = props.reflection
  if (!r?.moon || water.value === null || r.strength < 0.25) return null
  const depth = BOX.height - water.value
  return { cx: r.x * BOX.width, cy: water.value + depth * 0.5, rx: 30 + depth * 0.22, ry: depth * 0.55, opacity: Math.min(0.75, r.strength * 0.7) }
})
/** Brilhos do luar por cima das ondas: a trilha continua até perto de quem olha, alargando e piscando. */
const moonSparkles = computed(() => {
  const p = moonPath.value
  if (!p || water.value === null) return []
  const depth = BOX.height - water.value
  return Array.from({ length: 14 }, (_, k) => {
    const w = 8 + k * 3.2
    const jitter = (((k * 37) % 11) - 5) * (0.8 + k * 0.35)
    return {
      x: p.cx - w / 2 + jitter,
      y: water.value! + depth * 0.18 + k * depth * 0.058,
      w,
      opacity: Math.min(0.9, p.opacity * 1.2) * (1 - k / 18),
      delay: ((k * 0.43) % 2.2).toFixed(2),
    }
  })
})
const lakeRipples = [208, 219, 232, 248, 267, 289, 312]

const water = computed(() => (props.landscape === 'sea' ? SEA_HORIZON : props.landscape === 'lake' ? LAKE_SHORE : null))

/** Rastro de luz do sol/lua na água: traços que alargam e somem perto de quem olha. */
const glints = computed(() => {
  const r = props.reflection
  if (!r || water.value === null || r.strength <= 0) return []
  const cx = r.x * BOX.width
  return Array.from({ length: 9 }, (_, k) => {
    const w = 24 + k * 16
    return {
      x: cx - w / 2,
      y: water.value! + 5 + k * k * 1.9 + k * 4,
      w,
      opacity: r.strength * (1 - k / 11),
      delay: (k * 0.37) % 2.2,
    }
  })
})

const windowsOpacity = computed(() => Math.min(1, props.night * 1.6))
/**
 * Janelas que acendem e apagam (a cada 40 s a 2 min): um relógio de 1 s decide quem está apagada. Uma
 * animação CSS em cada janela fazia o navegador recalcular o SVG da cidade a cada quadro.
 */
const blinkClock = ref(Math.floor(Date.now() / 1000))
let blinkTimer: number | undefined
watch(
  () => !!city.value && windowsOpacity.value > 0 && !props.paused,
  (on) => {
    window.clearInterval(blinkTimer)
    if (on) blinkTimer = window.setInterval(() => (blinkClock.value = Math.floor(Date.now() / 1000)), 1000)
  },
  { immediate: true },
)
onBeforeUnmount(() => window.clearInterval(blinkTimer))
/** Apagada na segunda metade de cada ciclo, como a antiga animação `lights`. */
function windowStyle(w: { period: number; delay: number }) {
  if (!w.period || reduceMotion()) return undefined
  const phase = ((blinkClock.value + w.delay) % w.period) / w.period
  return phase >= 0.5 ? { fillOpacity: 0 } : undefined
}
const beaconsOpacity = computed(() => Math.min(1, Math.max(0, (props.night - 0.18) * 1.8)))
const skyglowOpacity = computed(() => Math.min(1, Math.max(0, (props.night - 0.12) * 1.35)))
const id = Math.random().toString(36).slice(2, 8) // ids únicos de gradiente/recorte
</script>

<template>
  <svg
    class="land"
    :class="{ paused, touchable: landscape === 'lake' || landscape === 'city' || landscape === 'station' || landscape === 'field' }"
    aria-hidden="true"
    :viewBox="`0 0 ${BOX.width} ${BOX.height}`"
    preserveAspectRatio="none"
    @click="touchLandscape"
  >
    <defs>
      <radialGradient :id="`moonpath-${id}`" cx="50%" cy="50%" r="50%">
        <stop offset="0" stop-color="#e6ecff" stop-opacity="0.55" />
        <stop offset="0.45" stop-color="#c9d6f5" stop-opacity="0.22" />
        <stop offset="1" stop-color="#c9d6f5" stop-opacity="0" />
      </radialGradient>
      <linearGradient :id="`water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="colors[0]" />
        <stop offset="1" :stop-color="colors[2]" />
      </linearGradient>
      <linearGradient :id="`lake-water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="lakeWaterColors.top" />
        <stop offset="0.38" :stop-color="lakeWaterColors.mid" />
        <stop offset="1" :stop-color="lakeWaterColors.deep" />
      </linearGradient>
      <linearGradient :id="`cover-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#f6f9ff" :stop-opacity="cover === 'snow' ? 0.8 : 0.55" />
        <stop :offset="cover === 'snow' ? 0.22 : 0.2" stop-color="#f6f9ff" :stop-opacity="cover === 'snow' ? 0.3 : 0.18" />
        <stop offset="1" stop-color="#f6f9ff" stop-opacity="0" />
      </linearGradient>
      <linearGradient :id="`skyglow-${id}`" x1="0" y1="1" x2="0" y2="0">
        <stop offset="0" stop-color="#ffb875" stop-opacity="0.25" />
        <stop offset="0.45" stop-color="#d48c7a" stop-opacity="0.12" />
        <stop offset="0.8" stop-color="#6c82c4" stop-opacity="0.04" />
        <stop offset="1" stop-color="#6c82c4" stop-opacity="0" />
      </linearGradient>
      <clipPath :id="`lake-${id}`">
        <rect x="0" :y="LAKE_SHORE" :width="BOX.width" :height="BOX.height - LAKE_SHORE" />
      </clipPath>
    </defs>

    <!-- Silhuetas: montanhas, colinas, dunas, campo, cidade, floresta -->
    <template v-if="layers">
      <rect
        v-if="city && skyglowOpacity > 0"
        class="city-skyglow"
        x="0"
        y="0"
        :width="BOX.width"
        height="225"
        :fill="`url(#skyglow-${id})`"
        :opacity="skyglowOpacity"
      />
      <path :d="layers[0]" :fill="colors[0]" />
      <path v-if="cover" :d="layers[0]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <g v-if="city && windowsOpacity > 0" class="city-windows back" :opacity="windowsOpacity * 0.5">
        <rect
          v-for="(w, i) in cityWindows[0]"
          :key="i"
          class="window"
          :class="w.tone"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="windowStyle(w)"
        />
      </g>
      <g v-if="city && beaconsOpacity > 0" :opacity="beaconsOpacity * 0.72">
        <g
          v-for="(b, i) in cityBeacons[0]"
          :key="`b0-${i}`"
          :transform="`translate(${b.x} ${b.y}) scale(${sx} 1)`"
        >
          <g class="city-beacon" :style="{ animationDuration: `${b.period}s`, animationDelay: `-${b.delay}s` }">
            <circle r="4" fill="#ff4a4a" fill-opacity="0.24" />
            <circle r="1.35" fill="#ff6262" />
          </g>
        </g>
      </g>
      <slot name="back" />
      <path :d="layers[1]" :fill="colors[1]" />
      <path v-if="cover" :d="layers[1]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <g v-if="city && windowsOpacity > 0" class="city-windows mid" :opacity="windowsOpacity">
        <rect
          v-for="(w, i) in cityWindows[1]"
          :key="i"
          class="window"
          :class="w.tone"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="windowStyle(w)"
        />
      </g>
      <g v-if="city && beaconsOpacity > 0" :opacity="beaconsOpacity">
        <g
          v-for="(b, i) in cityBeacons[1]"
          :key="`b1-${i}`"
          :transform="`translate(${b.x} ${b.y}) scale(${sx} 1)`"
        >
          <g class="city-beacon" :style="{ animationDuration: `${b.period}s`, animationDelay: `-${b.delay}s` }">
            <circle r="4.8" fill="#ff4a4a" fill-opacity="0.28" />
            <circle r="1.55" fill="#ff6262" />
          </g>
        </g>
      </g>
      <g v-if="xmasWindows.length && windowsOpacity > 0" class="xmas-windows" :opacity="windowsOpacity">
        <rect v-for="(w, i) in xmasWindows" :key="`xw-${i}`" :class="`xw xw${w.phase}`" :x="w.x" :y="w.y" :width="w.width" :height="w.height" :fill="w.color" />
      </g>
      <slot name="mid" />
      <path :d="layers[2]" :fill="colors[2]" />
      <path v-if="cover" :d="layers[2]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <g v-if="city && windowsOpacity > 0" class="city-windows front" :opacity="windowsOpacity * 0.76">
        <rect
          v-for="(w, i) in cityWindows[2]"
          :key="i"
          class="window"
          :class="w.tone"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="windowStyle(w)"
        />
      </g>
      <g v-if="xmasTreeSpot" :transform="`translate(${xmasTreeSpot.x} ${xmasTreeSpot.y - 4}) scale(${sx} 1)`">
        <XmasTree :x="0" :y="0" :h="24" :night="night" />
      </g>
      <slot name="front" />
      <template v-if="music && city">
        <MusicNotes v-for="(spot, i) in cityMusic" :key="`mn-${i}`" :night="night" :x="spot.x" :y="spot.y" :sx="sx" :scale="1.6" :dir="i % 2 ? -1 : 1" :seed="i + 12" />
      </template>
      <!-- Pássaros que levantam voo ao clicar num prédio -->
      <g
        v-for="fl in cityFlocks"
        :key="`fl-${fl.id}`"
        :transform="`translate(${fl.x} ${fl.y}) scale(${sx * fl.dir} 1)`"
      >
        <path
          v-for="(b, bi) in [[0, 0], [-9, 4], [-15, -2], [-6, -5]]"
          :key="bi"
          class="roof-bird"
          :style="{ animationDelay: `${bi * 0.12}s` }"
          :d="`M${b[0]! - 3.2} ${b[1]! - 1} Q${b[0]! - 1.5} ${b[1]! - 3} ${b[0]} ${b[1]} Q${b[0]! + 1.5} ${b[1]! - 3} ${b[0]! + 3.2} ${b[1]! - 1}`"
          fill="none"
          :stroke="night > 0.55 ? '#cfd8ee' : colors[2]"
          stroke-width="1.1"
          stroke-linecap="round"
          v-finished="() => bi === 3 && dropFlock(fl.id)"
        />
      </g>
    </template>

    <!-- Mar -->
    <template v-else-if="landscape === 'sea'">
      <path class="sea-cape" :d="seaCape" :fill="capeGrass" />
      <path class="cape-cliff" :d="seaCliff" :fill="capeCliff" />
      <path :d="seaCliffShade" :fill="capeCliffShadow" opacity="0.52" />
      <path v-if="cover" :d="seaCape" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <rect x="0" :y="SEA_HORIZON" :width="BOX.width" :height="BOX.height - SEA_HORIZON" :fill="`url(#water-${id})`" />
      <path
        class="cape-shore-foam"
        d="M0 150.6 Q70 149.4 140 150.8 T280 150.6 T434 150.4"
        fill="none"
        stroke="#eef6ff"
        stroke-width="2.2"
        stroke-linecap="round"
        :stroke-opacity="(0.32 + seaWind * 0.35) * (1 - night * 0.45)"
      />
      <rect
        v-for="(g, i) in glints"
        :key="i"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="2"
        rx="1"
        :fill="reflection!.color"
        :style="{ '--o': g.opacity, animationDelay: `-${g.delay}s` }"
      />
      <ellipse v-if="moonPath" :cx="moonPath.cx" :cy="moonPath.cy" :rx="moonPath.rx" :ry="moonPath.ry" :fill="`url(#moonpath-${id})`" :opacity="moonPath.opacity" />
      <FireworkGlints v-if="festive?.newYear" :water="SEA_HORIZON" />
      <slot name="back" />
      <g class="waves slow" :style="{ animationDuration: waveMidDuration }">
        <path :d="waveMid" :fill="colors[1]" fill-opacity="0.92" />
        <path class="wave-foam" :d="waveMid" fill="none" stroke="#eef6ff" stroke-width="1.4" :stroke-opacity="waveFoamOpacity * 0.75" />
      </g>
      <slot name="mid" />
      <g class="waves" :style="{ animationDuration: waveFrontDuration }">
        <path :d="waveFront" :fill="colors[2]" />
        <path class="wave-foam" :d="waveFront" fill="none" stroke="#eef6ff" stroke-width="1.8" :stroke-opacity="waveFoamOpacity" />
      </g>
      <rect
        v-for="(g, i) in moonSparkles"
        :key="`ms-${i}`"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="1.6"
        rx="0.8"
        fill="#eef2ff"
        :style="{ '--o': g.opacity, animationDelay: `-${g.delay}s` }"
      />
      <rect
        v-for="(g, i) in starGlints ?? []"
        :key="`sg-${i}`"
        class="glint"
        :x="g.x - g.w / 2"
        :y="g.y"
        :width="g.w"
        height="1.1"
        rx="0.55"
        :fill="g.color"
        :style="{ '--o': g.opacity, animationDelay: `-${(i * 0.37) % 2.2}s` }"
      />
      <slot name="front" />
    </template>

    <!-- Lago -->
    <template v-else-if="landscape === 'lake'">
      <path :d="lakeHills[0]" :fill="lakeMountainColors[0]" />
      <path v-if="lakeShades[0]" :d="lakeShades[0]" fill="#0b1020" :opacity="lakeShadeOpacity" />
      <path v-if="cover || lakeWintry" :d="lakeHills[0]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.45" />
      <path :d="lakeHills[1]" :fill="lakeMountainColors[1]" />
      <path v-if="lakeShades[1]" :d="lakeShades[1]" fill="#0b1020" :opacity="lakeShadeOpacity * 0.85" />
      <path v-if="cover || lakeWintry" :d="lakeHills[1]" :fill="`url(#cover-${id})`" :opacity="(1 - night * 0.45) * 0.75" />
      <slot name="back" />
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" :height="BOX.height - LAKE_SHORE" :fill="`url(#lake-water-${id})`" />
      <g :clip-path="`url(#lake-${id})`" opacity="0.32">
        <g class="shimmer">
          <g :transform="`translate(0 ${LAKE_SHORE * 2}) scale(1 -0.68)`">
            <path :d="lakeHills[0]" :fill="lakeMountainColors[0]" />
            <path :d="lakeHills[1]" :fill="lakeMountainColors[1]" />
          </g>
        </g>
      </g>
      <!-- Linhas sutis de espelho d'água -->
      <g :opacity="0.14 * (1 - night * 0.4)">
        <line
          v-for="(ry, ri) in lakeRipples"
          :key="`lr-${ri}`"
          :x1="((ri * 211) % 600)"
          :y1="ry"
          :x2="((ri * 211) % 600) + 220 + (ri % 3) * 140"
          :y2="ry"
          stroke="#e4f4ff"
          stroke-width="0.9"
          stroke-linecap="round"
        />
      </g>
      <rect
        v-for="(g, i) in glints"
        :key="i"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="2.2"
        rx="1.1"
        :fill="reflection!.color"
        :style="{ '--o': g.opacity * 0.9, animationDelay: `-${g.delay}s` }"
      />
      <ellipse v-if="moonPath" :cx="moonPath.cx" :cy="moonPath.cy" :rx="moonPath.rx" :ry="moonPath.ry" :fill="`url(#moonpath-${id})`" :opacity="moonPath.opacity" />
      <FireworkGlints v-if="festive?.newYear" :water="LAKE_SHORE" />
      <!-- Linha nítida de encontro da água com a margem -->
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" height="2" fill="#e6f5ff" :fill-opacity="0.26 * (1 - night * 0.55)" />
      <slot name="mid" />
      <g v-for="r in ripples" :key="r.id" :transform="`translate(${r.x} ${r.y}) scale(${sx} 1)`">
        <ellipse v-for="k in 3" :key="k" class="ripple" :style="{ animationDelay: `${(k - 1) * 0.35}s` }" rx="16" ry="3.5" fill="none" stroke="#ffffff" stroke-width="1" v-finished="() => k === 3 && dropRipple(r.id)" />
      </g>
      <rect
        v-for="(g, i) in moonSparkles"
        :key="`ms-${i}`"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="1.6"
        rx="0.8"
        fill="#eef2ff"
        :style="{ '--o': g.opacity, animationDelay: `-${g.delay}s` }"
      />
      <rect
        v-for="(g, i) in starGlints ?? []"
        :key="`sg-${i}`"
        class="glint"
        :x="g.x - g.w / 2"
        :y="g.y"
        :width="g.w"
        height="1.1"
        rx="0.55"
        :fill="g.color"
        :style="{ '--o': g.opacity, animationDelay: `-${(i * 0.37) % 2.2}s` }"
      />
      <slot name="front" />
    </template>
  </svg>

  <div v-if="fireflies.length && night > 0.3" class="fireflies" :class="{ paused }" :style="{ opacity: night }" aria-hidden="true">
    <span
      v-for="(f, i) in fireflies"
      :key="i"
      class="firefly"
      :style="{
        left: `${f.left}%`,
        bottom: `${f.bottom}px`,
        animationDuration: `${f.drift}s, ${f.pulse}s`,
        animationDelay: `-${f.delay}s, -${f.delay}s`,
      }"
    />
  </div>

  <SkyPlane
    v-if="landscape === 'city'"
    :active="night >= 0.22 || !wet"
    :night="night"
    :paused="paused"
    :width="width"
    :height="height"
    :often="often"
    :rare-event="rareEvent"
  />
</template>

<style scoped>
.land {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0;
  width: 100%;
  height: 340px;
}
/* Natal: pisca-pisca colorido em algumas janelas, em 3 tempos. */
.xw {
  animation: xw-blink 2.1s steps(1, end) infinite;
}
.xw1 {
  animation-delay: -0.7s;
}
.xw2 {
  animation-delay: -1.4s;
}
@keyframes xw-blink {
  0% {
    opacity: 1;
  }
  66% {
    opacity: 0.25;
  }
}
@media (prefers-reduced-motion: reduce) {
  .xw {
    animation: none;
  }
}
:root.deskweb-reduce-motion .xw {
  animation: none;
}
.window {
  fill: #ffd98a;
  fill-opacity: 0.85;
}
.window.soft {
  fill: #fff1d6;
  fill-opacity: 0.82;
}
.window.cool {
  fill: #b9dcff;
  fill-opacity: 0.74;
}
.city-beacon {
  animation: beacon-pulse ease-in-out infinite;
}
.roof-bird {
  opacity: 0;
  animation: roof-fly 2.3s ease-out forwards;
}
@keyframes roof-fly {
  0% {
    transform: translate(0, 2px) scale(0.7);
    opacity: 0;
  }
  15% {
    opacity: 0.85;
  }
  100% {
    transform: translate(42px, -48px) scale(1.05);
    opacity: 0;
  }
}
@keyframes beacon-pulse {
  0%,
  100% {
    opacity: 0.95;
  }
  50% {
    opacity: 0.2;
  }
}
.glint {
  opacity: var(--o);
  animation: shimmer 2.2s ease-in-out infinite alternate;
}
@keyframes shimmer {
  from {
    opacity: var(--o);
  }
  to {
    opacity: calc(var(--o) * 0.35);
  }
}
.waves {
  animation: waves 60s linear infinite;
}
.waves.slow {
  animation-duration: 110s;
}
.touchable {
  pointer-events: auto;
}
.shimmer {
  animation: shimmer-water 7s ease-in-out infinite alternate;
}
@keyframes shimmer-water {
  from {
    transform: translateX(-2px) scaleY(0.995);
  }
  to {
    transform: translateX(2px) scaleY(1.01);
  }
}
.ripple {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: ripple 2.2s ease-out forwards;
}
@keyframes ripple {
  from {
    transform: scale(0.15);
    opacity: 0.8;
  }
  to {
    transform: scale(2.2);
    opacity: 0;
  }
}
@keyframes waves {
  from {
    transform: translateX(0);
  }
  to {
    transform: translateX(-1440px);
  }
}
.fireflies {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0;
  height: 340px;
  pointer-events: none;
}
.firefly {
  position: absolute;
  width: 3px;
  height: 3px;
  border-radius: 50%;
  background: #e8f59a;
  box-shadow: 0 0 8px 2px rgba(214, 240, 110, 0.7);
  animation-name: wander, glow;
  animation-timing-function: ease-in-out, ease-in-out;
  animation-iteration-count: infinite, infinite;
  animation-direction: alternate, alternate;
}
@keyframes wander {
  0% {
    transform: translate(0, 0);
  }
  33% {
    transform: translate(18px, -14px);
  }
  66% {
    transform: translate(-10px, -26px);
  }
  100% {
    transform: translate(12px, -6px);
  }
}
@keyframes glow {
  0%,
  40% {
    opacity: 0;
  }
  70%,
  100% {
    opacity: 1;
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .waves,
  .glint,
  .city-beacon,
  .shimmer,
  .firefly {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .waves,
:root.deskweb-reduce-motion .glint,
:root.deskweb-reduce-motion .city-beacon,
:root.deskweb-reduce-motion .shimmer,
:root.deskweb-reduce-motion .firefly {
  animation: none;
}
</style>
