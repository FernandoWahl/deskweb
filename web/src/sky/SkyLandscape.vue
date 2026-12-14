<script setup lang="ts">
import { computed, ref } from 'vue'
import type { RareEventTrigger } from './debug'
import { litByCpu } from './life'
import {
  BOX,
  CITY_STATION_X,
  LAKE_SHORE,
  LAKE_HILL_PATHS,
  SEA_HORIZON,
  makeCity,
  makeFireflies,
  silhouettes,
  smoothLine,
  waveBand,
  type Landscape,
} from './landscapes'
import SkyPlane from './SkyPlane.vue'

export interface Reflection {
  /** Posição horizontal do sol ou da lua, de 0 a 1. */
  x: number
  color: string
  /** 0 a 1. */
  strength: number
}

const props = defineProps<{
  landscape: Landscape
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
  rareEvent?: RareEventTrigger | null
}>()

const emit = defineEmits<{ callTrain: [] }>()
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
const fireflies = computed(() => (props.landscape === 'field' || props.landscape === 'hills' ? allFireflies.slice(0, props.fireflyCount ?? 22) : []))

// Interação ao clicar: ondinhas na água do lago; na cidade, chama o trem na estação/viaduto ou alterna luzes e levanta pássaros nos prédios.
const ripples = ref<{ id: number; x: number; y: number }[]>([])
let rippleCount = 0
const sx = computed(() => BOX.width / Math.max(1, props.width))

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

// Mar: um cabo à esquerda no horizonte e duas faixas de ondas.
const seaCape = `${smoothLine([[0, 112], [110, 100], [240, 124], [360, 146], [430, 150]])} L1440 150 L1440 340 L0 340 Z`
const waveMid = waveBand(196, 4, 180)
const waveFront = waveBand(232, 6, 240)

// Lago: as duas camadas de trás das montanhas param na margem.
const lakeHills = LAKE_HILL_PATHS.map((d) => `${d} L1440 ${LAKE_SHORE} L0 ${LAKE_SHORE} Z`)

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
const beaconsOpacity = computed(() => Math.min(1, Math.max(0, (props.night - 0.18) * 1.8)))
const skyglowOpacity = computed(() => Math.min(1, Math.max(0, (props.night - 0.12) * 1.35)))
const id = Math.random().toString(36).slice(2, 8) // ids únicos de gradiente/recorte
</script>

<template>
  <svg
    class="land"
    :class="{ paused, touchable: landscape === 'lake' || landscape === 'city' }"
    aria-hidden="true"
    :viewBox="`0 0 ${BOX.width} ${BOX.height}`"
    preserveAspectRatio="none"
    @click="touchLandscape"
  >
    <defs>
      <linearGradient :id="`water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="colors[0]" />
        <stop offset="1" :stop-color="colors[2]" />
      </linearGradient>
      <linearGradient :id="`lake-water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="colors[1]" />
        <stop offset="1" :stop-color="colors[2]" />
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
      <g v-if="city" class="city-windows back" :opacity="windowsOpacity * 0.5">
        <rect
          v-for="(w, i) in cityWindows[0]"
          :key="i"
          class="window"
          :class="[w.tone, { blink: w.period > 0 }]"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="w.period ? { animationDuration: `${w.period}s`, animationDelay: `-${w.delay}s` } : undefined"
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
      <g v-if="city" class="city-windows mid" :opacity="windowsOpacity">
        <rect
          v-for="(w, i) in cityWindows[1]"
          :key="i"
          class="window"
          :class="[w.tone, { blink: w.period > 0 }]"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="w.period ? { animationDuration: `${w.period}s`, animationDelay: `-${w.delay}s` } : undefined"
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
      <slot name="mid" />
      <path :d="layers[2]" :fill="colors[2]" />
      <path v-if="cover" :d="layers[2]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <g v-if="city" class="city-windows front" :opacity="windowsOpacity * 0.76">
        <rect
          v-for="(w, i) in cityWindows[2]"
          :key="i"
          class="window"
          :class="[w.tone, { blink: w.period > 0 }]"
          :x="w.x"
          :y="w.y"
          :width="w.width"
          :height="w.height"
          :style="w.period ? { animationDuration: `${w.period}s`, animationDelay: `-${w.delay}s` } : undefined"
        />
      </g>
      <slot name="front" />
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
          @animationend="bi === 3 && dropFlock(fl.id)"
        />
      </g>
    </template>

    <!-- Mar -->
    <template v-else-if="landscape === 'sea'">
      <path :d="seaCape" :fill="colors[0]" />
      <rect x="0" :y="SEA_HORIZON" :width="BOX.width" :height="BOX.height - SEA_HORIZON" :fill="`url(#water-${id})`" />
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
      <slot name="back" />
      <g class="waves slow"><path :d="waveMid" :fill="colors[1]" fill-opacity="0.92" /></g>
      <slot name="mid" />
      <g class="waves"><path :d="waveFront" :fill="colors[2]" /></g>
      <slot name="front" />
    </template>

    <!-- Lago -->
    <template v-else-if="landscape === 'lake'">
      <path :d="lakeHills[0]" :fill="colors[0]" />
      <path :d="lakeHills[1]" :fill="colors[1]" />
      <path v-if="cover" :d="lakeHills[0]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <slot name="back" />
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" :height="BOX.height - LAKE_SHORE" :fill="`url(#lake-water-${id})`" />
      <g :clip-path="`url(#lake-${id})`" opacity="0.35">
        <g class="shimmer">
          <g :transform="`translate(0 ${LAKE_SHORE * 2}) scale(1 -1)`">
            <path :d="lakeHills[0]" :fill="colors[0]" />
            <path :d="lakeHills[1]" :fill="colors[1]" />
          </g>
        </g>
      </g>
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
        :style="{ '--o': g.opacity * 0.8, animationDelay: `-${g.delay}s` }"
      />
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" height="1.5" fill="#ffffff" fill-opacity="0.08" />
      <slot name="mid" />
      <g v-for="r in ripples" :key="r.id" :transform="`translate(${r.x} ${r.y}) scale(${sx} 1)`">
        <ellipse v-for="k in 3" :key="k" class="ripple" :style="{ animationDelay: `${(k - 1) * 0.35}s` }" rx="16" ry="3.5" fill="none" stroke="#ffffff" stroke-width="1" @animationend="k === 3 && dropRipple(r.id)" />
      </g>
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
.window.blink {
  animation: lights steps(1) infinite;
}
@keyframes lights {
  50% {
    fill-opacity: 0;
  }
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
  .window.blink,
  .city-beacon,
  .shimmer,
  .firefly {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .waves,
:root.deskweb-reduce-motion .glint,
:root.deskweb-reduce-motion .window.blink,
:root.deskweb-reduce-motion .city-beacon,
:root.deskweb-reduce-motion .shimmer,
:root.deskweb-reduce-motion .firefly {
  animation: none;
}
</style>
