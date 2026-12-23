<script setup lang="ts">
// Vida e cenário detalhado da Floresta (SVG 1440×340):
// `back`: raios de sol entre as copas (god rays), árvores sazonais, torre de observação florestal (fire lookout),
//         lobo raro em noites de lua e neblina entre camadas.
// `mid`:  cabana de guarda-florestal com chaminé + fogueira (reagem à CPU), lanterna de agentes, cervo, urso raro e coruja em voo.
// `front`: riacho da clareira, samambaias/cogumelos/pedras, coruja no galho, raposa e vaga-lumes (reagem à Rede).
import { computed, ref, watch } from 'vue'
import { vFinished } from './finished'
import { gustLean } from './gust'
import type { RareEventTrigger } from './debug'
import {
  FOREST_CABIN_X,
  FOREST_CAMPFIRE_X,
  FOREST_TOWER_X,
  forestGroundY,
} from './landscapes'
import type { CityAgentState, Moments, Season } from './life'
import { useRecurring } from './recurring'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import EasterBunny from './EasterBunny.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import XmasTree from './XmasTree.vue'
import XmasWreath from './XmasWreath.vue'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  /** Rajada de vento (SkyScene): inclina as plantas por alguns segundos. */
  gust?: boolean
  snowy: boolean
  fog: number
  cloudCover: number
  puddles: boolean
  /** Posição horizontal do sol no SVG (0..1440), ou null à noite. */
  sunX: number | null
  width: number
  paused: boolean
  often?: boolean
  /** CPU (0..100): controla intensidade da fogueira e fumaça da chaminé da cabana. */
  cpu?: number | null
  /** Rede (0..1): acelera o pulso de rádio da torre e aumenta a quantidade de vaga-lumes. */
  traffic?: number
  /** Agentes IA: 'working' acende holofote verde-ciano na torre; 'waiting' pulsa sinalizador e lanterna em âmbar. */
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const uid = Math.random().toString(36).slice(2, 8)
/** Inclinação na rajada (o balanço normal continua por dentro). */
const leanStyle = computed(() => ({ transform: `rotate(${props.gust ? gustLean(props.wind).toFixed(1) : 0}deg)` }))
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const wintry = computed(() => props.snowy || props.season === 'winter')
const between = (min: number, max: number) => min + Math.random() * (max - min)

const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 35) / 100)))
const hasCpuOverride = computed(() => props.cpu !== null && props.cpu !== undefined)
const trafficLevel = computed(() => Math.min(1, Math.max(0, props.traffic ?? 0.25)))

// ——— Caminhantes / voadores ———
interface WalkFrame {
  x: number
  y: number
}
interface Walk {
  id: number
  frames: WalkFrame[]
  duration: number
  flip: boolean
}
const played = new WeakSet<Element>()
function play(el: unknown, walk: Walk, done: () => void) {
  if (!(el instanceof Element) || played.has(el)) return
  played.add(el)
  const last = walk.frames.length - 1
  const frames = walk.frames.map((p, i) => ({
    transform: `translate(${p.x}px, ${p.y}px)`,
    opacity: i === 0 || i === last ? 0 : 1,
  }))
  const anim = el.animate(frames, { duration: walk.duration * 1000, easing: 'linear', fill: 'forwards' })
  anim.onfinish = done
}

function makeTrail(layer: 0 | 1 | 2, fromX: number, toX: number, yOff = 2): WalkFrame[] {
  const steps = 6
  return Array.from({ length: steps + 1 }, (_, i) => {
    const x = fromX + ((toX - fromX) * i) / steps
    return { x, y: forestGroundY(layer, Math.max(0, Math.min(1440, x))) + yOff }
  })
}

function useWalker(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Walk, 'id'>) {
  const walk = ref<Walk | null>(null)
  let id = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? between(3, 6) : delay(first)),
    () => {
      if (!walk.value) walk.value = { ...make(), id: ++id }
    },
  )
  return walk
}

// Cervo: amanhecer e entardecer na clareira (mid)
const makeDeer = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const start = between(180, 760)
  const [from, to] = toRight ? [start, start + 280] : [start + 280, start]
  return { frames: makeTrail(1, from, to, 10), duration: 30, flip: !toRight }
}
const deer = useWalker(
  () => props.part === 'mid' && (props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(10, 35) : between(65, 160)),
  makeDeer,
)

// Urso raro: caminha devagar no plano médio (dia ou crepúsculo)
const makeBear = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const start = between(520, 960)
  const [from, to] = toRight ? [start, start + 220] : [start + 220, start]
  return { frames: makeTrail(1, from, to, 9), duration: 42, flip: !toRight }
}
const bear = useWalker(
  () => props.part === 'mid' && (day.value || props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(120, 260) : between(320, 640)),
  makeBear,
)

// Coruja em voo silencioso à noite entre as copas (mid)
const makeOwlFlight = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const [from, to] = toRight ? [140, 1280] : [1280, 140]
  const y0 = between(96, 134)
  return {
    frames: [
      { x: from, y: y0 },
      { x: from + (to - from) * 0.35, y: y0 - 12 },
      { x: from + (to - from) * 0.7, y: y0 + 6 },
      { x: to, y: y0 - 6 },
    ],
    duration: 24,
    flip: !toRight,
  }
}
const owlFlight = useWalker(
  () => props.part === 'mid' && props.night > 0.55,
  (first) => (first ? between(25, 70) : between(120, 260)),
  makeOwlFlight,
)

// Raposa correndo na borda da frente (dia e crepúsculo)
const makeFox = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const start = between(220, 920)
  const [from, to] = toRight ? [start, start + 260] : [start + 260, start]
  return { frames: makeTrail(2, from, to, 6), duration: 18, flip: !toRight }
}
const fox = useWalker(
  () => props.part === 'front' && (day.value || props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(25, 80) : between(110, 240)),
  makeFox,
)

// Lobo raro na crista ao fundo em noites escuras (aparece parado uivando por ~18s)
const wolf = ref<{ id: number; x: number; y: number } | null>(null)
let wolfId = 0
const spawnWolf = () => {
  const wx = 210
  wolf.value = { id: ++wolfId, x: wx, y: forestGroundY(0, wx) + 1 }
}
useRecurring(
  () => props.part === 'back' && props.night > 0.65 && !props.paused,
  (first) => (props.often ? between(8, 16) : first ? between(140, 320) : between(420, 900)),
  () => {
    if (!wolf.value) spawnWolf()
  },
)

// Triggers manuais do menu de debug
const manualFireflies = ref(false)
let manualId = 8000
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    if (kind === 'deer' && props.part === 'mid') deer.value = { ...makeDeer(), id: ++manualId }
    else if (kind === 'bear' && props.part === 'mid') bear.value = { ...makeBear(), id: ++manualId }
    else if (kind === 'owl' && props.part === 'mid') owlFlight.value = { ...makeOwlFlight(), id: ++manualId }
    else if (kind === 'fox' && props.part === 'front') fox.value = { ...makeFox(), id: ++manualId }
    else if (kind === 'wolf' && props.part === 'back') spawnWolf()
    else if (kind === 'fireflies' && props.part === 'front') {
      manualFireflies.value = true
      window.setTimeout(() => (manualFireflies.value = false), 35_000)
    }
  },
)

// ——— Raios de sol suaves (god rays) filtrando entre as copas ———
const godRaysOpacity = computed(() => {
  if (props.night > 0.35 || props.cloudCover > 0.6) return 0
  const sunStrength = props.moments.dawn || props.moments.dusk ? 0.3 : props.moments.day ? 0.22 : 0
  return Number((sunStrength * (1 - props.cloudCover * 1.15) * (1 - props.night * 2.2)).toFixed(3))
})
const rayTilt = computed(() => {
  if (props.sunX == null) return 38
  // Inclina os raios vindo da direção do sol
  return Math.round(((720 - props.sunX) / 720) * 68)
})
const rayColor = computed(() => (props.moments.dawn || props.moments.dusk ? '#ffd596' : '#fff4d4'))
const GOD_RAYS = [
  { x: 240, w: 36, op: 0.72 },
  { x: 540, w: 52, op: 0.95 },
  { x: 860, w: 44, op: 0.85 },
  { x: 1180, w: 38, op: 0.68 },
]

// ——— Neblina entre camadas ———
const forestMist = [180, 520, 860, 1200].map((x) => ({ x, y: forestGroundY(1, x) + 12 }))
const mistOpacity = computed(() => {
  if (props.fog > 0.15) return Math.min(0.85, 0.35 + props.fog * 0.55)
  if (props.moments.dawn) return 0.62
  if (props.puddles) return 0.38
  return 0
})

// ——— Torre de observação florestal (back, à direita) ———
const tower = { x: FOREST_TOWER_X, y: forestGroundY(0, FOREST_TOWER_X) + 3 }
const towerWood = computed(() => mixHex(props.colors[0], '#4e3729', 0.62 * (1 - props.night * 0.72)))
const towerRoof = computed(() => mixHex(props.colors[0], '#2e241f', 0.65 * (1 - props.night * 0.7)))
const towerLit = computed(() => props.night > 0.22 || props.fog > 0.35 || props.agentState === 'working' || props.agentState === 'waiting')
const towerBeamColor = computed(() => '#ffe49e')
const towerBeaconColor = computed(() => {
  if (props.agentState === 'waiting') return '#ffb340'
  if (props.agentState === 'working') return '#ffdc82'
  return '#ff6454'
})
const towerBeamDuration = computed(() => `${(props.agentState === 'working' ? 5.6 : 9.4).toFixed(1)}s`)

// ——— Cabana de guarda-florestal e fogueira (mid, na clareira) ———
const cabin = { x: FOREST_CABIN_X, y: forestGroundY(1, FOREST_CABIN_X) + 5 }
const campfire = { x: FOREST_CAMPFIRE_X, y: forestGroundY(1, FOREST_CAMPFIRE_X) + 6 }
const cabinWall = computed(() => mixHex(props.colors[1], '#8e5c3a', 0.72 * (1 - props.night * 0.78)))
const cabinRoof = computed(() => mixHex(props.colors[1], '#42291e', 0.72 * (1 - props.night * 0.75)))
const cabinPuffs = Array.from({ length: 4 }, (_, k) => ({ r: 1.1 + k * 0.55, delay: k * 1.35 }))

// Fumaça da chaminé reage à CPU sem mudar animationDuration (evita resetar quando a CPU oscila)
const cabinSmokeOpacity = computed(() => {
  if (!hasCpuOverride.value) return wintry.value || props.night > 0.45 ? 0.62 : 0.35
  if (cpuLoad.value <= 0) return wintry.value ? 0.16 : 0
  const base = wintry.value ? 0.28 : props.night > 0.45 ? 0.22 : 0.14
  return Number(Math.min(0.95, base + cpuLoad.value * 0.74).toFixed(2))
})

// Fogueira reage à CPU: 0% apagada; 100% chama alta e halo forte
const campfireStrength = computed(() => {
  if (hasCpuOverride.value && cpuLoad.value <= 0) return 0
  const timeBoost = props.night > 0.25 || props.moments.dusk || props.moments.dawn ? 1 : 0.65
  const raw = hasCpuOverride.value ? cpuLoad.value : 0.45 * timeBoost
  return Number(Math.min(1, raw * (0.65 + 0.35 * timeBoost)).toFixed(2))
})
const campfireScale = computed(() => Number((0.55 + campfireStrength.value * 0.75).toFixed(2)))

const porchLampColor = computed(() => {
  if (props.agentState === 'waiting') return '#ffb340'
  return '#ffdf8e'
})
const porchLampOn = computed(() => props.night > 0.2 || props.agentState === 'waiting' || props.agentState === 'working')

// ——— Primeiro plano: riacho, samambaias, cogumelos, coruja e vaga-lumes ———
const streamColor = computed(() =>
  wintry.value
    ? mixHex(props.colors[2], '#c9ddf0', 0.45 * (1 - props.night * 0.55))
    : mixHex(props.colors[2], props.night > 0.5 ? '#263a5c' : '#5889b2', 0.52),
)
const ferns = [130, 260, 520, 680, 910, 1140, 1310].map((x, i) => ({
  x,
  y: forestGroundY(2, x) + 4,
  scale: 0.85 + (i % 3) * 0.18,
  delay: (i * 0.7) % 4,
}))
const mushrooms = [242, 488, 660, 938, 1285].map((x, i) => ({
  x,
  y: forestGroundY(2, x) + 5,
  red: i % 2 === 0,
}))
const owlPerch = { x: 248, y: forestGroundY(2, 248) - 24 }

// Vaga-lumes da floresta (no front, à noite fora do inverno ou trigger manual): quantidade cresce com a Rede
const ALL_FIREFLIES = Array.from({ length: 24 }, (_, i) => {
  const x = 60 + ((i * 197 + 43) % 1320)
  const y = forestGroundY(2, x) - 8 - ((i * 29) % 44)
  return {
    x,
    y,
    r: 0.9 + (i % 3) * 0.35,
    dur: 3.4 + (i % 5) * 0.9,
    delay: (i * 0.73) % 5,
  }
})
const fireflies = computed(() => {
  if (!manualFireflies.value && (props.night < 0.4 || props.season === 'winter' || props.snowy)) return []
  const count = manualFireflies.value ? 24 : Math.round(6 + trafficLevel.value * 18)
  return ALL_FIREFLIES.slice(0, count)
})
</script>

<template>
  <!-- ========== BACK ========== -->
  <template v-if="part === 'back'">
    <!-- Raios de sol difusos atravessando as copas (fade suave no topo e nas bordas) -->
    <g v-if="godRaysOpacity > 0" class="god-rays" :opacity="godRaysOpacity">
      <defs>
        <linearGradient :id="`ray-${uid}`" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" :stop-color="rayColor" stop-opacity="0" />
          <stop offset="0.32" :stop-color="rayColor" stop-opacity="0.45" />
          <stop offset="0.68" :stop-color="rayColor" stop-opacity="0.28" />
          <stop offset="1" :stop-color="rayColor" stop-opacity="0" />
        </linearGradient>
        <filter :id="`rayblur-${uid}`" x="-20%" y="-10%" width="140%" height="120%">
          <feGaussianBlur stdDeviation="9" />
        </filter>
      </defs>
      <g :filter="`url(#rayblur-${uid})`">
        <polygon
          v-for="(r, i) in GOD_RAYS"
          :key="i"
          :points="`${r.x - r.w * 0.38 - rayTilt * 0.45},0 ${r.x + r.w * 0.38 - rayTilt * 0.45},0 ${r.x + r.w * 1.15 + rayTilt},215 ${r.x - r.w * 0.55 + rayTilt},215`"
          :fill="`url(#ray-${uid})`"
          :opacity="r.op"
        />
      </g>
    </g>

    <!-- Torre de observação florestal (fire lookout) -->
    <g class="forest-tower" :transform="`translate(${tower.x} ${tower.y}) scale(${sx} 1)`">
      <defs>
        <radialGradient :id="`twglow-${uid}`">
          <stop offset="0" :stop-color="towerBeamColor" stop-opacity="0.72" />
          <stop offset="0.55" :stop-color="towerBeamColor" stop-opacity="0.22" />
          <stop offset="1" :stop-color="towerBeamColor" stop-opacity="0" />
        </radialGradient>
        <linearGradient :id="`twbeam-${uid}`" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" :stop-color="towerBeamColor" stop-opacity="0.55" />
          <stop offset="1" :stop-color="towerBeamColor" stop-opacity="0" />
        </linearGradient>
      </defs>

      <!-- Estrutura treliçada de sustentação -->
      <g :stroke="towerWood" stroke-width="1.2" stroke-linecap="round" fill="none">
        <line x1="-6.5" y1="0" x2="-4.2" y2="-30" />
        <line x1="6.5" y1="0" x2="4.2" y2="-30" />
        <line x1="-5.8" y1="-10" x2="5.8" y2="-10" stroke-width="0.8" />
        <line x1="-5" y1="-20" x2="5" y2="-20" stroke-width="0.8" />
        <line x1="-6.2" y1="-2" x2="5.4" y2="-10" stroke-width="0.7" opacity="0.85" />
        <line x1="6.2" y1="-2" x2="-5.4" y2="-10" stroke-width="0.7" opacity="0.85" />
        <line x1="-5.4" y1="-10" x2="4.6" y2="-20" stroke-width="0.7" opacity="0.85" />
        <line x1="5.4" y1="-10" x2="-4.6" y2="-20" stroke-width="0.7" opacity="0.85" />
        <line x1="-4.6" y1="-20" x2="4" y2="-30" stroke-width="0.7" opacity="0.85" />
        <line x1="4.6" y1="-20" x2="-4" y2="-30" stroke-width="0.7" opacity="0.85" />
      </g>

      <!-- Passarela / guarda-corpo -->
      <rect x="-8.5" y="-31" width="17" height="1.8" :fill="towerRoof" />
      <line x1="-8" y1="-33.2" x2="8" y2="-33.2" :stroke="towerWood" stroke-width="0.6" />

      <!-- Cabine de observação -->
      <rect x="-5.8" y="-39.5" width="11.6" height="8.5" :fill="towerWood" />
      <!-- Halo e feixe de holofote quando acesa -->
      <circle v-if="towerLit" class="tower-halo" cx="0" cy="-36" r="17" :fill="`url(#twglow-${uid})`" :opacity="Math.max(0.5, dark)" />
      <g v-if="towerLit" class="tower-beam" :style="{ animationDuration: towerBeamDuration }">
        <path d="M0 -36 L-92 -12 L-92 -28 Z" :fill="`url(#twbeam-${uid})`" :opacity="agentState === 'working' ? 0.85 : 0.48" />
      </g>
      <!-- Janelas panorâmicas da torre -->
      <rect
        x="-4.6"
        y="-38"
        width="9.2"
        height="3.4"
        rx="0.4"
        :fill="towerLit ? '#ffe39a' : '#9eb8cf'"
        :opacity="towerLit ? 0.96 : 0.55"
      />
      <line x1="-1.5" y1="-38" x2="-1.5" y2="-34.6" :stroke="towerRoof" stroke-width="0.5" />
      <line x1="1.5" y1="-38" x2="1.5" y2="-34.6" :stroke="towerRoof" stroke-width="0.5" />

      <!-- Telhado inclinado + neve no inverno -->
      <path d="M-8.5 -39.2 L0 -44.2 L8.5 -39.2 Z" :fill="towerRoof" />
      <path v-if="wintry" d="M-8 -39.3 L0 -44.2 L8 -39.3 L6.6 -39.3 L0 -42.8 L-6.6 -39.3 Z" fill="#f0f5ff" :opacity="0.9 * (1 - night * 0.4)" />

      <!-- Antena de rádio + ondas de transmissão (reagem à Rede) -->
      <line x1="0" y1="-44.2" x2="0" y2="-52" :stroke="towerRoof" stroke-width="0.7" />
      <circle
        class="tower-beacon"
        :class="agentState || 'idle'"
        cx="0"
        cy="-52.2"
        :r="agentState && agentState !== 'idle' ? 1.45 : 1"
        :fill="towerBeaconColor"
        :opacity="towerLit ? 0.95 : 0.45"
      />
      <circle
        v-if="trafficLevel > 0.1 || agentState === 'working'"
        class="tower-radio"
        cx="0"
        cy="-52.2"
        r="3"
        fill="none"
        stroke="#ffe39a"
        stroke-width="0.65"
        :stroke-opacity="Math.min(1, 0.35 + trafficLevel * 0.65)"
      />
    </g>

    <!-- Lobo raro uivando na crista em noites de lua -->
    <g
      v-if="wolf"
      :key="wolf.id"
      class="forest-wolf"
      :transform="`translate(${wolf.x} ${wolf.y}) scale(${sx} 1)`"
      v-finished="() => (wolf = null)"
    >
      <path d="M-7 0 L-5.5 -6 L-2 -8 L3 -7.5 L5.5 -12.5 L8.5 -14.2 L7.6 -10.8 L5.5 -6 L6.2 0 L4.5 0 L3.8 -4.2 L-2.6 -4.2 L-3.6 0 Z" :fill="colors[1]" />
      <path d="M-6.5 -5.5 Q-10.5 -4.2 -11.5 -1.5" fill="none" :stroke="colors[1]" stroke-width="1.3" stroke-linecap="round" />
    </g>

    <!-- Neblina baixa entre as fileiras -->
    <g v-if="mistOpacity > 0" class="mist" :style="{ opacity: mistOpacity }">
      <defs>
        <radialGradient :id="`fmist-${uid}`">
          <stop offset="0" stop-color="#ffffff" stop-opacity="0.72" />
          <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
        </radialGradient>
      </defs>
      <ellipse v-for="(m, i) in forestMist" :key="i" :cx="m.x" :cy="m.y" rx="240" ry="18" :fill="`url(#fmist-${uid})`" />
    </g>
  </template>

  <!-- ========== MID ========== -->
  <template v-else-if="part === 'mid'">
    <!-- Cabana de guarda-florestal na clareira -->
    <g class="forest-cabin" :transform="`translate(${cabin.x} ${cabin.y}) scale(${sx * 1.25} 1.25)`">
      <defs>
        <radialGradient :id="`fcab-glow-${uid}`">
          <stop offset="0" stop-color="#ffd98a" stop-opacity="0.65" />
          <stop offset="0.55" stop-color="#ffba5c" stop-opacity="0.2" />
          <stop offset="1" stop-color="#ffba5c" stop-opacity="0" />
        </radialGradient>
        <radialGradient :id="`fporch-${uid}`">
          <stop offset="0" :stop-color="porchLampColor" stop-opacity="0.72" />
          <stop offset="1" :stop-color="porchLampColor" stop-opacity="0" />
        </radialGradient>
      </defs>

      <!-- Reflexo suave da luz na clareira -->
      <ellipse v-if="night > 0.25" cx="0" cy="2" rx="22" ry="4.2" :fill="`url(#fcab-glow-${uid})`" :opacity="dark * 0.75" />
      <circle v-if="night > 0.25" cx="-3.5" cy="-6" r="15" :fill="`url(#fcab-glow-${uid})`" :opacity="dark * 0.7" />

      <!-- Fumaça da chaminé (reage à CPU) -->
      <g class="forest-cabin-smoke" :opacity="cabinSmokeOpacity" transform="translate(7.5 -20.5)">
        <circle
          v-for="(p, k) in cabinPuffs"
          :key="k"
          class="steam-puff"
          :r="(p.r * (0.85 + cpuLoad * 0.45)).toFixed(2)"
          :fill="night > 0.5 ? '#a2acc2' : '#eef2f7'"
          :style="{
            '--dx': `${(6 + wind * 20).toFixed(1)}px`,
            animationDelay: `-${p.delay}s`,
          }"
        />
      </g>

      <!-- Chaminé de pedra -->
      <rect x="6" y="-20.5" width="3.2" height="7" :fill="cabinRoof" />
      <!-- Pilha de lenha ao lado esquerdo -->
      <g transform="translate(-14.5 -2.2)">
        <circle v-for="lx in [0, 1.8, 3.6, 0.9, 2.7]" :key="lx" :cx="lx" :cy="lx % 1 === 0 ? 1 : -0.6" r="0.9" :fill="cabinWall" />
      </g>
      <!-- Corpo da cabana de toras -->
      <rect x="-11" y="-11" width="22" height="11" :fill="cabinWall" />
      <line v-for="ly in [-8.4, -5.8, -3.2]" :key="ly" x1="-11" :y1="ly" x2="11" :y2="ly" :stroke="cabinRoof" stroke-width="0.4" opacity="0.55" />
      <!-- Telhado em duas águas + neve no inverno -->
      <path d="M-13.5 -10.5 L0 -19.5 L13.5 -10.5 Z" :fill="cabinRoof" />
      <path v-if="wintry" d="M-13.5 -10.5 L0 -19.5 L13.5 -10.5 L11.5 -10.5 L0 -18 L-11.5 -10.5 Z" fill="#f3f7ff" :opacity="0.92 * (1 - night * 0.4)" />
      <!-- Porta e varanda -->
      <rect x="3.2" y="-7.2" width="4" height="7.2" :fill="cabinRoof" />
      <!-- Janela principal iluminada -->
      <rect x="-7.4" y="-7.6" width="6.2" height="4.4" rx="0.3" :fill="night > 0.25 ? '#ffe194' : '#c6dced'" :opacity="night > 0.25 ? 0.95 : 0.65" />
      <line x1="-4.3" y1="-7.6" x2="-4.3" y2="-3.2" :stroke="cabinRoof" stroke-width="0.45" />
      <line x1="-7.4" y1="-5.4" x2="-1.2" y2="-5.4" :stroke="cabinRoof" stroke-width="0.45" />
      <!-- Lanterna da varanda (sinaliza agentes esperando/trabalhando) -->
      <g v-if="porchLampOn" class="porch-lamp" :class="agentState || 'idle'">
        <circle cx="8.6" cy="-7.6" r="6.5" :fill="`url(#fporch-${uid})`" />
        <circle cx="8.6" cy="-7.6" r="1.15" :fill="porchLampColor" />
      </g>
      <MusicNotes v-if="music" :night="night" :x="-4" :y="-16" :scale="1.3" :dir="-1" :seed="4" />
      <!-- Natal: árvore na janela, luzinhas no telhado e guirlanda na porta -->
      <template v-if="festive?.christmas">
        <XmasTree :x="-4.3" :y="-3.4" :h="3.8" :night="night" />
        <XmasLights :night="night" :x1="-13.5" :y1="-10.5" :x2="0" :y2="-19.5" :sag="0.3" :count="6" :r="0.45" />
        <XmasLights :night="night" :x1="0" :y1="-19.5" :x2="13.5" :y2="-10.5" :sag="0.3" :count="6" :r="0.45" :seed="2" />
        <XmasWreath :x="5.2" :y="-4.6" :r="1" />
      </template>
      <template v-if="festive?.halloween">
        <Pumpkin :x="-9" :y="0" :s="0.8" :night="night" />
        <Pumpkin :x="9" :y="0" :s="0.7" :night="night" />
      </template>
      <template v-if="festive?.easter">
        <EasterEggs :x="-9" :y="0" :s="0.8" :night="night" :seed="0" />
        <EasterEggs :x="9" :y="0" :s="0.7" :night="night" :seed="1" />
        <EasterBunny :x="22" :y="0" :s="0.8" :range="7" :night="night" :paused="paused" :delay="5" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-13.5" :y1="-10.5" :x2="0" :y2="-19.5" :sag="0.3" :count="5" :r="0.45" />
        <Bunting :night="night" :x1="0" :y1="-19.5" :x2="13.5" :y2="-10.5" :sag="0.3" :count="5" :r="0.45" :seed="2" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-13.5" :y1="-10.5" :x2="0" :y2="-19.5" :sag="0.3" :count="5" :r="0.45" />
        <Serpentine :night="night" :x1="0" :y1="-19.5" :x2="13.5" :y2="-10.5" :sag="0.3" :count="5" :r="0.45" :seed="2" />
      </template>
    </g>

    <!-- Fogueira na clareira (reage diretamente à CPU) -->
    <g class="forest-campfire" :transform="`translate(${campfire.x} ${campfire.y}) scale(${sx * 1.2} 1.2)`">
      <defs>
        <radialGradient :id="`fire-glow-${uid}`">
          <stop offset="0" stop-color="#ffad42" stop-opacity="0.72" />
          <stop offset="0.55" stop-color="#ff6a2b" stop-opacity="0.22" />
          <stop offset="1" stop-color="#ff6a2b" stop-opacity="0" />
        </radialGradient>
      </defs>
      <!-- Pedras e toras em X -->
      <ellipse cx="0" cy="0.6" rx="5.5" ry="1.4" :fill="mixHex(colors[1], '#241a14', 0.6)" />
      <line x1="-4" y1="0.4" x2="4" y2="-1.2" :stroke="cabinRoof" stroke-width="1.1" stroke-linecap="round" />
      <line x1="4" y1="0.4" x2="-4" y2="-1.2" :stroke="cabinRoof" stroke-width="1.1" stroke-linecap="round" />

      <!-- Chama, halo e faíscas (somem quando CPU = 0%) -->
      <g v-if="campfireStrength > 0" class="campfire-active" :opacity="campfireStrength">
        <circle cx="0" cy="-3.5" :r="10 + campfireStrength * 10" :fill="`url(#fire-glow-${uid})`" />
        <g class="fire-flame" :transform="`scale(${campfireScale})`">
          <path d="M-3 0 Q-3.5 -5 0 -9.5 Q3.5 -5 3 0 Z" fill="#ff7326" />
          <path d="M-1.8 0 Q-2 -3.6 0 -6.4 Q2 -3.6 1.8 0 Z" fill="#ffd86b" />
        </g>
        <circle
          v-for="k in 3"
          :key="k"
          class="fire-spark"
          :cx="(k - 2) * 1.8"
          cy="-4"
          r="0.6"
          fill="#ffe48f"
          :style="{ animationDelay: `-${k * 0.7}s` }"
        />
      </g>
    </g>

    <!-- Cervo caminhando na clareira -->
    <g v-if="deer" :key="deer.id" class="forest-deer" :ref="(el) => play(el, deer!, () => (deer = null))" opacity="0" :fill="colors[2]" :stroke="colors[2]">
      <g :transform="`scale(${sx * (deer.flip ? -1 : 1) * 0.92} 0.92)`">
        <ellipse cx="0" cy="-12" rx="9" ry="4" stroke="none" />
        <path d="M7 -14 L10 -20 L13 -20 L12.5 -17 L9 -12 Z" stroke="none" />
        <path d="M11 -20 L10 -25 M11 -21 L14 -25 M10 -23 L8 -25" fill="none" stroke-width="0.9" />
        <path d="M-6 -9 L-7 0 M-3 -9 L-3 0 M4 -9 L4.5 0 M7 -9 L8 0" fill="none" stroke-width="1.3" />
      </g>
    </g>

    <!-- Urso raro atravessando o plano médio -->
    <g v-if="bear" :key="bear.id" class="forest-bear" :ref="(el) => play(el, bear!, () => (bear = null))" opacity="0" :fill="mixHex(colors[2], '#2b1f19', 0.45)">
      <g :transform="`scale(${sx * (bear.flip ? -1 : 1)} 1)`">
        <ellipse cx="0" cy="-9.5" rx="11.5" ry="6.2" />
        <circle cx="11.2" cy="-11.2" r="4" />
        <circle cx="9.6" cy="-14.6" r="1.2" />
        <ellipse cx="14.6" cy="-10.4" rx="2" ry="1.4" />
        <rect x="-8.5" y="-5" width="3.4" height="5.5" rx="1.2" />
        <rect x="-2.2" y="-5" width="3.2" height="5.5" rx="1.2" />
        <rect x="4.5" y="-5" width="3.4" height="5.5" rx="1.2" />
      </g>
    </g>

    <!-- Coruja voando silenciosamente à noite -->
    <g v-if="owlFlight" :key="owlFlight.id" class="forest-owl-flight" :ref="(el) => play(el, owlFlight!, () => (owlFlight = null))" opacity="0">
      <g :transform="`scale(${sx * (owlFlight.flip ? -1 : 1)} 1)`">
        <path class="owl-wings" d="M-14 -1 Q-7 -8 0 -1 Q7 -8 14 -1 Q7 -2 0 1.5 Q-7 -2 -14 -1 Z" :fill="mixHex(colors[2], '#b6a898', 0.35)" />
      </g>
    </g>
  </template>

  <!-- ========== FRONT ========== -->
  <template v-else>
    <!-- Riacho suave na clareira da frente -->
    <path
      class="forest-stream"
      d="M350 205 Q395 212 430 220 Q468 228 525 236 L556 236 Q492 226 450 218 Q412 210 368 204 Z"
      :fill="streamColor"
      :opacity="0.58 * (1 - night * 0.25)"
    />

    <!-- Samambaias balançando e cogumelos na borda da frente -->
    <g v-if="!wintry" class="forest-floor">
      <g
        v-for="(f, i) in ferns"
        :key="`fn-${i}`"
        :transform="`translate(${f.x} ${f.y}) scale(${sx * f.scale} ${f.scale})`"
      >
        <g class="lean" :style="leanStyle"><g class="fern-sway" :style="{ animationDelay: `-${f.delay}s`, '--a': `${(3 + wind * 9).toFixed(1)}deg` }" :stroke="mixHex(colors[2], '#2c5c39', 0.55 * (1 - night * 0.65))" stroke-width="0.9" fill="none" stroke-linecap="round">
          <path d="M0 0 Q-4 -6 -8 -8 M0 0 Q-1 -7 -2 -11 M0 0 Q4 -6 8 -7" />
        </g></g>
      </g>
      <g v-for="(m, i) in mushrooms" :key="`ms-${i}`" :transform="`translate(${m.x} ${m.y}) scale(${sx} 1)`" :opacity="1 - night * 0.65">
        <rect x="-0.5" y="-3" width="1" height="3" fill="#e8dfd2" />
        <path d="M-2.2 -2.8 Q0 -5.6 2.2 -2.8 Z" :fill="m.red ? '#c94c3a' : '#d8a657'" />
      </g>
    </g>

    <!-- Olhos da coruja pousada à noite -->
    <g v-if="night > 0.48" :transform="`translate(${owlPerch.x} ${owlPerch.y}) scale(${sx} 1)`" :opacity="Math.min(1, (night - 0.48) * 2)">
      <g class="owl-eyes">
        <circle cx="-2.4" cy="0" r="1.4" fill="#ffd34d" />
        <circle cx="2.4" cy="0" r="1.4" fill="#ffd34d" />
      </g>
    </g>

    <!-- Raposa atravessando o primeiro plano -->
    <g v-if="fox" :key="fox.id" class="forest-fox" :ref="(el) => play(el, fox!, () => (fox = null))" opacity="0">
      <g :transform="`scale(${sx * (fox.flip ? -1 : 1)} 1)`">
        <g class="fox-trot">
          <!-- Cauda felpuda com ponta branca -->
          <path d="M-5 -4.5 Q-11 -7.2 -13.5 -3.8 Q-10 -2 -5 -3.2 Z" :fill="mixHex(colors[2], '#c95c2a', 0.8 * (1 - night * 0.6))" />
          <circle cx="-13" cy="-4" r="1.2" fill="#f3eee6" :opacity="1 - night * 0.55" />
          <!-- Corpo e cabeça -->
          <ellipse cx="0" cy="-4.2" rx="5.5" ry="2.2" :fill="mixHex(colors[2], '#c95c2a', 0.8 * (1 - night * 0.6))" />
          <path d="M4.2 -5.4 L7.5 -7.2 L9.8 -5.4 L6.5 -4 Z" :fill="mixHex(colors[2], '#c95c2a', 0.8 * (1 - night * 0.6))" />
          <path d="M5.6 -6.8 L6.2 -9 L7.2 -6.8 Z" :fill="mixHex(colors[2], '#c95c2a', 0.8 * (1 - night * 0.6))" />
          <path d="M-3.5 -2.4 L-4 0 M-1.5 -2.4 L-1 0 M2.4 -2.4 L2 0 M4.2 -2.4 L4.8 0" stroke="#2a1d17" stroke-width="0.85" />
        </g>
      </g>
    </g>

    <!-- Vaga-lumes da floresta à noite (quantidade reage à Rede) -->
    <g v-if="fireflies.length" class="forest-fireflies">
      <g v-for="(ff, i) in fireflies" :key="i" :transform="`translate(${ff.x} ${ff.y}) scale(${sx} 1)`">
        <circle
          class="ff-dot"
          cx="0"
          cy="0"
          :r="ff.r"
          fill="#e7ff8c"
          :style="{ animationDuration: `${ff.dur}s`, animationDelay: `-${ff.delay}s` }"
        />
      </g>
    </g>
  </template>
</template>

<style scoped>
/* Rajada: inclina a planta inteira para o lado do vento e volta devagar. */
.lean {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  transition: transform 2.2s ease-in-out;
}
.mist {
  transition: opacity 14s linear;
}
.mist ellipse {
  animation: forest-drift 42s ease-in-out infinite alternate;
}
@keyframes forest-drift {
  to {
    transform: translateX(54px);
  }
}
.tower-beam {
  transform-box: view-box;
  transform-origin: 0 -36px;
  animation: tower-sweep 9.4s ease-in-out infinite;
}
@keyframes tower-sweep {
  0%,
  100% {
    transform: scaleX(1);
    opacity: 0.78;
  }
  50% {
    transform: scaleX(-1);
    opacity: 0.92;
  }
}
.tower-beacon.waiting,
.porch-lamp.waiting {
  animation: forest-pulse 1.1s ease-in-out infinite;
}
@keyframes forest-pulse {
  50% {
    opacity: 0.25;
  }
}
.tower-radio {
  transform-box: fill-box;
  transform-origin: center;
  animation: radio-wave 3.4s ease-out infinite;
}
@keyframes radio-wave {
  0% {
    transform: scale(0.4);
    opacity: 0.75;
  }
  100% {
    transform: scale(4.2);
    opacity: 0;
  }
}
.steam-puff {
  opacity: 0;
  animation: fsteam-rise 5.4s ease-out infinite;
}
@keyframes fsteam-rise {
  0% {
    transform: translate(0, 0) scale(0.5);
    opacity: 0;
  }
  20% {
    opacity: 0.85;
  }
  100% {
    transform: translate(var(--dx), -22px) scale(1.7);
    opacity: 0;
  }
}
.fire-flame {
  transform-box: fill-box;
  transform-origin: center bottom;
  animation: flame-flicker 0.65s ease-in-out infinite alternate;
}
@keyframes flame-flicker {
  0% {
    transform: scaleY(0.92) skewX(-3deg);
  }
  100% {
    transform: scaleY(1.08) skewX(3deg);
  }
}
.fire-spark {
  opacity: 0;
  animation: spark-up 2.2s ease-out infinite;
}
@keyframes spark-up {
  0% {
    transform: translate(0, 0);
    opacity: 0.95;
  }
  100% {
    transform: translate(5px, -18px);
    opacity: 0;
  }
}
.forest-wolf {
  opacity: 0;
  animation: wolf-howl 16s ease-in-out forwards;
}
@keyframes wolf-howl {
  0%,
  100% {
    opacity: 0;
  }
  12%,
  86% {
    opacity: 0.92;
  }
}
.owl-wings {
  transform-box: fill-box;
  transform-origin: center;
  animation: owl-flap 1.2s ease-in-out infinite alternate;
}
@keyframes owl-flap {
  from {
    transform: scaleY(0.72);
  }
  to {
    transform: scaleY(1.18);
  }
}
.owl-eyes {
  transform-box: fill-box;
  transform-origin: center;
  animation: owl-blink 7s infinite;
}
@keyframes owl-blink {
  0%,
  92%,
  100% {
    transform: scaleY(1);
  }
  95% {
    transform: scaleY(0.1);
  }
}
.fern-sway {
  transform-box: fill-box;
  transform-origin: bottom center;
  animation: fern-move 4.8s ease-in-out infinite alternate;
}
@keyframes fern-move {
  from {
    transform: rotate(calc(var(--a) * -0.4));
  }
  to {
    transform: rotate(var(--a));
  }
}
.fox-trot {
  animation: fox-bob 0.45s ease-in-out infinite alternate;
}
@keyframes fox-bob {
  from {
    transform: translateY(0);
  }
  to {
    transform: translateY(-1.4px);
  }
}
.ff-dot {
  animation: ff-glow 4s ease-in-out infinite;
}
@keyframes ff-glow {
  0%,
  100% {
    opacity: 0.1;
    transform: translate(0, 0);
  }
  50% {
    opacity: 0.95;
    transform: translate(4px, -6px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .mist ellipse,
  .tower-beam,
  .tower-beacon,
  .porch-lamp,
  .tower-radio,
  .steam-puff,
  .fire-flame,
  .fire-spark,
  .owl-wings,
  .owl-eyes,
  .fern-sway,
  .fox-trot,
  .ff-dot {
    animation: none;
  }
}
:root.deskweb-reduce-motion .mist ellipse,
:root.deskweb-reduce-motion .tower-beam,
:root.deskweb-reduce-motion .tower-beacon,
:root.deskweb-reduce-motion .porch-lamp,
:root.deskweb-reduce-motion .tower-radio,
:root.deskweb-reduce-motion .steam-puff,
:root.deskweb-reduce-motion .fire-flame,
:root.deskweb-reduce-motion .fire-spark,
:root.deskweb-reduce-motion .owl-wings,
:root.deskweb-reduce-motion .owl-eyes,
:root.deskweb-reduce-motion .fern-sway,
:root.deskweb-reduce-motion .fox-trot,
:root.deskweb-reduce-motion .ff-dot {
  animation: none;
}
</style>
