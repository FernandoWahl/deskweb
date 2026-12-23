<script setup lang="ts">
// Vida no mar, no SVG 1440×340 da paisagem, em três alturas:
// `back` (cabo completo com farol, casa do faroleiro, píer, ilhota, navio no horizonte, iceberg e veleiro),
// `mid` (bóia luminosa, pesqueiro noturno, golfinhos, baleia, submarino e navio fantasma na neblina),
// `front` (bioluminescência nas ondas e espuma de arrebentação).
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { vFinished } from './finished'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import XmasTree from './XmasTree.vue'
import XmasWreath from './XmasWreath.vue'
import { seeded } from './geometry'
import type { RareEventTrigger } from './debug'
import type { CityAgentState, Moments, Season } from './life'
import { useRecurring, useSmoothAnimation } from './recurring'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  snowy: boolean
  /** 0 a 1 (neblina acende o farol mesmo de dia e pode invocar o navio fantasma à noite). */
  fog: number
  /** Tempestade acende o farol de dia e recolhe barcos menores. */
  storm: boolean
  width: number
  paused: boolean
  often?: boolean
  cpu?: number | null
  traffic?: number
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const uid = Math.random().toString(36).slice(2, 8)
const lighter = computed(() => mixHex(props.colors[2], props.colors[0], 0.55))
const capeColor = computed(() => mixHex(props.colors[0], props.night > 0.5 ? '#1b2c21' : '#4a6d45', 0.68 - props.night * 0.1))
const rockColor = computed(() => mixHex(props.colors[1], props.night > 0.5 ? '#2b231e' : '#7d634c', 0.74 - props.night * 0.1))
const rockShadow = computed(() => mixHex(rockColor.value, '#17110d', 0.38))
const coastalTree = computed(() => mixHex(props.colors[0], props.night > 0.5 ? '#122218' : '#2e5234', 0.72 - props.night * 0.1))
const between = (min: number, max: number) => min + Math.random() * (max - min)

/** Farol acende à noite ou, como um farol real, de dia com neblina ou tempestade. */
const lighthouseLit = computed(() => props.night > 0.3 || props.fog > 0.2 || props.storm || props.agentState === 'working')
const beamOpacity = computed(() =>
  props.night > 0.3
    ? dark.value * 0.48
    : Math.min(0.45, Math.max(props.fog * 0.5, props.storm ? 0.34 : 0, props.agentState === 'working' ? 0.28 : 0)),
)
const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 20) / 100)))
const beamEl = ref<SVGGElement | null>(null)
const beamRate = computed(() =>
  props.paused ? 0 : 1 + cpuLoad.value * 0.9 + (props.agentState === 'working' ? 0.35 : 0),
)
useSmoothAnimation(
  beamEl,
  [
    { transform: 'scaleX(1)', offset: 0 },
    { transform: 'scaleX(0.04)', opacity: 0.9, offset: 0.25 },
    { transform: 'scaleX(-1)', offset: 0.5 },
    { transform: 'scaleX(0.04)', opacity: 0.05, offset: 0.75 },
    { transform: 'scaleX(1)', offset: 1 },
  ],
  8_800,
  () => beamRate.value,
)
const pierLampColor = computed(() => {
  if (props.agentState === 'working') return '#38e29d'
  if (props.agentState === 'waiting') return '#ffb340'
  return props.night > 0.22 ? '#fff4c8' : lighter.value
})
const pierLampLit = computed(() => props.night > 0.22 || props.agentState === 'working' || props.agentState === 'waiting')
const seaTrafficFactor = computed(() => 1.25 - Math.min(1, Math.max(0, props.traffic ?? 0.25)) * 0.65)

const lighthouse = { x: 112, y: 100 }
const keeperHouse = { x: 162, y: 108 }
const pier = { x: 356, y: 149 }
const island = { x: 1298, y: 151 }
const buoy = { x: 295, y: 201 }

const keeperSmoke = computed(() => props.season === 'winter' || props.snowy || props.moments.dawn)
const houseWall = computed(() => mixHex(props.colors[0], '#f2efe6', 0.72 * (1 - props.night * 0.72)))
const houseRoof = computed(() => mixHex(props.colors[0], '#b54a3c', 0.78 * (1 - props.night * 0.72)))

// ——— Quem navega (Web Animations API, igual ao LandLife) ———
interface Walk {
  id: number
  frames: { x: number; y: number }[]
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
    offset: i / last,
  }))
  const animation = el.animate(frames, { duration: walk.duration * 1000, easing: 'linear', fill: 'forwards' })
  animation.onfinish = done
}

function useWalker(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Walk, 'id'>) {
  const walk = ref<Walk | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!walk.value) walk.value = { ...make(), id: ++count }
    },
  )
  return walk
}

const lane = (y: number, minX: number, maxX: number, length: number) => {
  const toRight = Math.random() < 0.5
  const start = between(minX, Math.max(minX, maxX - length))
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: [0, 0.5, 1].map((t) => ({ x: from + (to - from) * t, y })), flip: !toRight }
}

// Barco à vela diurno (recolhe na tempestade; mais frequente com tráfego de rede).
const boat = useWalker(
  () => props.part === 'back' && props.night < 0.85 && !props.storm,
  (first) => (first ? between(18, 65) : between(80, 210)) * seaTrafficFactor.value,
  () => ({ ...lane(178, 140, 1320, 860), duration: 105 }),
)

// Navio no horizonte (dia e noite — mais frequente com tráfego de rede ou agentes trabalhando).
const ship = useWalker(
  () => props.part === 'back',
  (first) => (first ? between(14, 50) : between(80, 195)) * seaTrafficFactor.value * (props.agentState === 'working' ? 0.65 : 1),
  () => ({ ...lane(150, 445, 1220, 740), duration: 135 }),
)

// Barco pesqueiro noturno com lanterna quente na proa.
const fisher = useWalker(
  () => props.part === 'mid' && props.night > 0.35 && !props.storm,
  (first) => (first ? between(18, 60) : between(80, 200)),
  () => ({ ...lane(206, 120, 1340, 760), duration: 92 }),
)

// Navio fantasma na neblina à noite (easter egg raro).
const ghostShip = useWalker(
  () => props.part === 'mid' && props.night > 0.45 && props.fog > 0.25,
  (first) => (first ? between(40, 120) : between(180, 420)),
  () => ({ ...lane(202, 220, 1260, 680), duration: 68 }),
)

// ——— Eventos pontuais (Spot) ———
interface Spot {
  id: number
  x: number
  y: number
  dir?: 1 | -1
}

function useSpot(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Spot, 'id'>) {
  const spot = ref<Spot | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!spot.value) spot.value = { ...make(), id: ++count }
    },
  )
  return spot
}

// Baleia saltando: rara.
const whale = useSpot(
  () => props.part === 'mid' && props.night < 0.85,
  (first) => (first ? between(110, 360) : between(280, 820)),
  () => ({ x: between(480, 1280), y: 226 }),
)

// Cardume de golfinhos saltando em sequência (dia, amanhecer e entardecer).
const dolphins = useSpot(
  () => props.part === 'mid' && (day.value || props.moments.dawn || props.moments.dusk) && !props.storm,
  (first) => (first ? between(25, 80) : between(70, 180)),
  () => ({ x: between(380, 1180), y: 218, dir: Math.random() < 0.5 ? 1 : -1 }),
)

// Periscópio de submarino (easter egg muito raro).
const submarine = useSpot(
  () => props.part === 'mid',
  (first) => (first ? between(180, 480) : between(360, 960)),
  () => ({ x: between(420, 1180), y: 212 }),
)

// ——— Iceberg (inverno nevado ou forçado no Debug) e Bioluminescência (noite de verão ou forçada no Debug) ———
const forcedIceberg = ref(false)
const forcedBiolum = ref(false)
const showIceberg = computed(() => props.part === 'back' && ((props.season === 'winter' && props.snowy) || forcedIceberg.value))
const showBiolum = computed(() => props.part === 'front' && ((props.season === 'summer' && props.night > 0.65) || forcedBiolum.value))

const bioSparks = (() => {
  const rand = seeded(907)
  return Array.from({ length: 18 }, () => ({
    x: 40 + rand() * 1360,
    y: 233 + rand() * 36,
    w: 8 + rand() * 20,
    delay: (rand() * 5).toFixed(2),
    duration: (2.4 + rand() * 2.8).toFixed(2),
  }))
})()

const timers: number[] = []
onBeforeUnmount(() => timers.forEach((t) => window.clearTimeout(t)))

// ——— Disparo manual de eventos raros pelo Menu de Debug ———
let manualId = 80_000
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    const id = ++manualId
    if (kind === 'boat' && props.part === 'back') boat.value = { ...lane(178, 160, 1280, 820), duration: 60, id }
    else if (kind === 'ship' && props.part === 'back') ship.value = { ...lane(150, 460, 1200, 700), duration: 65, id }
    else if (kind === 'iceberg' && props.part === 'back') {
      forcedIceberg.value = true
      timers.push(window.setTimeout(() => (forcedIceberg.value = false), 45_000))
    } else if (kind === 'whale' && props.part === 'mid') whale.value = { id, x: between(500, 1220), y: 226 }
    else if (kind === 'dolphins' && props.part === 'mid') dolphins.value = { id, x: between(420, 1120), y: 218, dir: Math.random() < 0.5 ? 1 : -1 }
    else if (kind === 'fisher' && props.part === 'mid') fisher.value = { ...lane(206, 180, 1260, 740), duration: 55, id }
    else if (kind === 'submarine' && props.part === 'mid') submarine.value = { id, x: between(480, 1140), y: 212 }
    else if (kind === 'ghostship' && props.part === 'mid') ghostShip.value = { ...lane(202, 260, 1220, 660), duration: 48, id }
    else if (kind === 'biolum' && props.part === 'front') {
      forcedBiolum.value = true
      timers.push(window.setTimeout(() => (forcedBiolum.value = false), 30_000))
    }
  },
)
</script>

<template>
  <!-- ==================== BACK: Cabo completo, Píer, Ilhota, Iceberg, Navio e Veleiro ==================== -->
  <template v-if="part === 'back'">
    <!-- Trilha na encosta do cabo descendo do farol/casa até o píer -->
    <path
      d="M168 111 Q235 126 300 138 T358 148"
      fill="none"
      :stroke="mixHex(rockColor, '#e6dac4', 0.45 * (1 - night * 0.7))"
      stroke-width="1.6"
      stroke-dasharray="3 2.5"
      opacity="0.82"
    />

    <!-- Vegetação costeira e pedras na encosta do cabo -->
    <g v-for="(tr, ti) in [{ x: 42, y: 109, s: 0.9 }, { x: 64, y: 105, s: 1.05 }, { x: 205, y: 118, s: 0.95 }, { x: 248, y: 126, s: 0.85 }]" :key="ti" :transform="`translate(${tr.x} ${tr.y}) scale(${sx * tr.s} ${tr.s})`">
      <path d="M-4.5 1 L0 -10 L4.5 1 Z" :fill="coastalTree" />
      <path d="M-3.5 -3 L0 -12.5 L3.5 -3 Z" :fill="coastalTree" />
    </g>

    <!-- Farol (acende à noite, na neblina e na tempestade) -->
    <g class="sea-lighthouse" :transform="`translate(${lighthouse.x} ${lighthouse.y + 2}) scale(${sx} 1)`">
      <defs>
        <linearGradient :id="`beam-${uid}`" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stop-color="#fff8d6" stop-opacity="0.78" />
          <stop offset="0.35" stop-color="#ffeaa8" stop-opacity="0.28" />
          <stop offset="1" stop-color="#ffeaa8" stop-opacity="0" />
        </linearGradient>
        <linearGradient :id="`beam-back-${uid}`" x1="1" y1="0" x2="0" y2="0">
          <stop offset="0" stop-color="#fff8d6" stop-opacity="0.45" />
          <stop offset="1" stop-color="#ffeaa8" stop-opacity="0" />
        </linearGradient>
        <radialGradient :id="`lh-halo-${uid}`">
          <stop offset="0" stop-color="#ffffff" stop-opacity="0.95" />
          <stop offset="0.22" stop-color="#fff0b8" stop-opacity="0.65" />
          <stop offset="0.55" stop-color="#ffd57a" stop-opacity="0.2" />
          <stop offset="1" stop-color="#ffd57a" stop-opacity="0" />
        </radialGradient>
        <linearGradient :id="`tower-wash-${uid}`" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#ffe8a3" stop-opacity="0.42" />
          <stop offset="1" stop-color="#ffe8a3" stop-opacity="0" />
        </linearGradient>
      </defs>
      <!-- Fachos rotativos (principal + secundário oposto; acelera com a CPU sem trancos) -->
      <g v-if="lighthouseLit" ref="beamEl" class="beam" :opacity="beamOpacity">
        <path d="M0 -34 L440 -70 L440 -4 Z" :fill="`url(#beam-${uid})`" />
        <path d="M0 -34 L-180 -50 L-180 -20 Z" :fill="`url(#beam-back-${uid})`" />
      </g>
      <!-- Torre do farol -->
      <path d="M-5.5 0 L-3 -30 L3 -30 L5.5 0 Z" :fill="lighter" />
      <path v-if="lighthouseLit" d="M-4.6 -12 L-3 -30 L3 -30 L4.6 -12 Z" :fill="`url(#tower-wash-${uid})`" :opacity="beamOpacity * 1.4" />
      <rect x="-4.8" y="-21" width="9.6" height="3.2" fill="#c0473f" :opacity="1 - night * 0.65" />
      <rect x="-4.8" y="-11" width="9.6" height="3.2" fill="#c0473f" :opacity="1 - night * 0.65" />
      <!-- Janelinha da escada da torre acesa à noite -->
      <rect x="-1" y="-16.8" width="2" height="3.2" rx="0.8" :fill="night > 0.25 ? '#ffe094' : colors[2]" :opacity="night > 0.25 ? dark * 0.95 : 0.7" />
      <rect x="-4.5" y="-31.5" width="9" height="1.6" :fill="colors[2]" />
      <!-- Lanterna de vidro e cúpula -->
      <rect x="-3" y="-36.5" width="6" height="5" :fill="lighthouseLit ? '#fff7d4' : lighter" />
      <path d="M-3.8 -36.5 Q0 -40.8 3.8 -36.5 Z" fill="#c0473f" :opacity="1 - night * 0.55" />
      <!-- Halo radial atmosférico + núcleo brilhante da lanterna -->
      <g v-if="lighthouseLit" :opacity="Math.min(1, beamOpacity * 1.85)">
        <circle cx="0" cy="-34" r="28" :fill="`url(#lh-halo-${uid})`" />
        <circle cx="0" cy="-34" r="2.6" fill="#ffffff" />
      </g>
    </g>

    <!-- Casa do faroleiro ao lado do farol -->
    <g class="keeper-house" :transform="`translate(${keeperHouse.x} ${keeperHouse.y + 2}) scale(${sx} 1)`">
      <defs>
        <radialGradient :id="`house-glow-${uid}`">
          <stop offset="0" stop-color="#ffd98a" stop-opacity="0.52" />
          <stop offset="0.45" stop-color="#ffbe6b" stop-opacity="0.18" />
          <stop offset="1" stop-color="#ffbe6b" stop-opacity="0" />
        </radialGradient>
        <linearGradient :id="`win-spill-${uid}`" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#ffe39a" stop-opacity="0.42" />
          <stop offset="1" stop-color="#ffe39a" stop-opacity="0" />
        </linearGradient>
      </defs>
      <!-- Halo quente suave envolvendo a casa à noite -->
      <ellipse v-if="night > 0.22" cx="0" cy="-4.5" rx="28" ry="18" :fill="`url(#house-glow-${uid})`" :opacity="Math.min(1, (night - 0.22) * 1.5)" />
      <MusicNotes v-if="music" :night="night" :x="-4" :y="-14" :scale="1.6" :seed="5" />
      <rect x="-9.5" y="-9.5" width="19" height="9.5" :fill="houseWall" />
      <rect x="4.8" y="-16" width="2.6" height="6" :fill="houseWall" />
      <path d="M-11.2 -9.5 L0 -16.8 L11.2 -9.5 Z" :fill="houseRoof" />
      <path v-if="snowy" d="M-10.8 -9.5 L0 -16.8 L10.8 -9.5 L9 -8.6 L0 -15 L-9 -8.6 Z" fill="#f3f7ff" :opacity="1 - night * 0.45" />
      <!-- Porta central com luz de varanda -->
      <rect x="-1.5" y="-5.8" width="3" height="5.8" rx="0.4" :fill="mixHex(colors[2], '#5e3c28', 0.65 * (1 - night * 0.5))" />
      <circle v-if="night > 0.22" cx="0" cy="-6.8" r="0.7" fill="#fff5cc" :opacity="dark" />
      <!-- Janelas com brilho quente e cruzeta -->
      <rect x="-7.2" y="-6.8" width="3.8" height="3.6" rx="0.4" :fill="night > 0.22 ? '#ffe49e' : colors[2]" :opacity="night > 0.22 ? Math.min(1, dark * 1.1) : 0.72" />
      <rect x="3.4" y="-6.8" width="3.8" height="3.6" rx="0.4" :fill="night > 0.22 ? '#ffe49e' : colors[2]" :opacity="night > 0.22 ? Math.min(1, dark * 1.05) : 0.72" />
      <g v-if="night > 0.22" :opacity="Math.min(1, (night - 0.22) * 1.5)">
        <rect x="-6.4" y="-6.1" width="2.2" height="2.2" rx="0.2" fill="#fff8dc" opacity="0.85" />
        <rect x="4.2" y="-6.1" width="2.2" height="2.2" rx="0.2" fill="#fff8dc" opacity="0.8" />
        <!-- Luz derramando das janelas e da porta sobre o chão -->
        <path d="M-7.2 -3.2 L-3.4 -3.2 L-1.8 4.5 L-9.5 4.5 Z" :fill="`url(#win-spill-${uid})`" />
        <path d="M3.4 -3.2 L7.2 -3.2 L9.5 4.5 L1.8 4.5 Z" :fill="`url(#win-spill-${uid})`" />
      </g>
      <!-- Natal: árvore na janela, luzinhas no telhado e guirlanda na porta -->
      <template v-if="festive?.christmas">
        <XmasTree :x="-5.3" :y="-3.3" :h="3.2" :night="night" />
        <XmasLights :night="night" :x1="-11.2" :y1="-9.5" :x2="0" :y2="-16.8" :sag="0.3" :count="5" :r="0.42" />
        <XmasLights :night="night" :x1="0" :y1="-16.8" :x2="11.2" :y2="-9.5" :sag="0.3" :count="5" :r="0.42" :seed="2" />
        <XmasWreath :x="0" :y="-4" :r="0.9" />
      </template>
      <template v-if="festive?.halloween">
        <Pumpkin :x="-8" :y="0" :s="0.75" :night="night" />
        <Pumpkin :x="7.5" :y="0" :s="0.65" :night="night" />
      </template>
      <template v-if="festive?.easter">
        <EasterEggs :x="-8" :y="0" :s="0.75" :night="night" :seed="0" />
        <EasterEggs :x="7.5" :y="0" :s="0.65" :night="night" :seed="1" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-11.2" :y1="-9.5" :x2="0" :y2="-16.8" :sag="0.3" :count="4" :r="0.42" />
        <Bunting :night="night" :x1="0" :y1="-16.8" :x2="11.2" :y2="-9.5" :sag="0.3" :count="4" :r="0.42" :seed="2" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-11.2" :y1="-9.5" :x2="0" :y2="-16.8" :sag="0.3" :count="4" :r="0.42" />
        <Serpentine :night="night" :x1="0" :y1="-16.8" :x2="11.2" :y2="-9.5" :sag="0.3" :count="4" :r="0.42" :seed="2" />
      </template>
      <g v-if="keeperSmoke" transform="translate(6.1 -16.8)" opacity="0.45">
        <circle
          v-for="k in 3"
          :key="k"
          class="chimney-puff"
          :r="1.3 + k * 0.65"
          fill="#eef3ff"
          :style="{ '--dx': `${(6 + wind * 18).toFixed(1)}px`, animationDelay: `-${k * 1.6}s` }"
        />
      </g>
    </g>

    <!-- Píer de madeira com lampião e barquinho atracado -->
    <g class="sea-pier" :transform="`translate(${pier.x} ${pier.y}) scale(${sx} 1)`">
      <defs v-if="pierLampLit">
        <radialGradient :id="`pier-glow-${uid}`">
          <stop offset="0" :stop-color="pierLampColor" stop-opacity="0.72" />
          <stop offset="0.45" :stop-color="pierLampColor" stop-opacity="0.24" />
          <stop offset="1" :stop-color="pierLampColor" stop-opacity="0" />
        </radialGradient>
      </defs>
      <g :fill="mixHex(colors[2], '#5e4532', 0.48 * (1 - night * 0.5))">
        <rect x="0" y="0" width="56" height="2" rx="0.4" />
        <rect v-for="px in [8, 22, 36, 50]" :key="px" :x="px" y="2" width="1.8" height="10" />
      </g>
      <!-- Lampião na ponta do píer com halo radial, reflexo na água e sinal de agentes -->
      <rect x="52.5" y="-9.5" width="1" height="9.5" :fill="colors[2]" />
      <circle
        class="pier-lamp"
        :class="agentState || 'idle'"
        cx="53"
        cy="-10"
        r="1.3"
        :fill="pierLampColor"
      />
      <g v-if="pierLampLit" :opacity="agentState && agentState !== 'idle' ? 0.95 : Math.min(1, (night - 0.22) * 1.6)">
        <circle cx="53" cy="-10" r="13" :fill="`url(#pier-glow-${uid})`" />
        <ellipse cx="53" cy="5.5" rx="6" ry="1.4" :fill="pierLampColor" opacity="0.28" />
      </g>
      <!-- Barquinho atracado balançando na água -->
      <g class="docked-boat" transform="translate(68 3)">
        <path d="M-8 0 L8 0 L5.5 3 L-5.5 3 Z" :fill="mixHex(colors[2], '#d6d2c8', 0.5 * (1 - night * 0.7))" />
        <line x1="-8" y1="0" x2="-14" y2="-2.2" stroke="#b9b4a8" stroke-width="0.45" opacity="0.6" />
        <line x1="0" y1="0" x2="0" y2="-8" :stroke="colors[2]" stroke-width="0.7" />
      </g>
    </g>

    <!-- Ilhota rochosa à direita no horizonte com vegetação no topo e espuma na base -->
    <g class="sea-island" :transform="`translate(${island.x} ${island.y}) scale(${sx} 1)`">
      <path d="M-56 0 L-36 -18 L-14 -12 L8 -26 L34 -14 L54 0 Z" :fill="rockColor" />
      <path d="M-36 -18 L-14 -12 L8 -26 L22 -18 L12 -14 L-12 -8 L-34 -13 Z" :fill="capeColor" />
      <path d="M8 -26 L18 0 L54 0 L34 -14 Z" :fill="rockShadow" opacity="0.52" />
      <path v-if="snowy" d="M-36 -18 L-28 -12 L-14 -12 L8 -26 L22 -18 L12 -16 L8 -21 L-12 -9 L-36 -14 Z" fill="#f2f6ff" :opacity="0.82 * (1 - night * 0.45)" />
      <!-- Pinheirinhos costeiros na ilhota -->
      <path d="M-28 -14 L-25 -23 L-22 -14 Z M2 -22 L5.5 -33 L9 -22 Z" :fill="coastalTree" />
      <!-- Espuma quebrando na base da ilhota -->
      <ellipse class="shore-foam" cx="0" cy="0.6" rx="59" ry="1.6" fill="#eef6ff" :opacity="0.3 + wind * 0.3" />
    </g>

    <!-- Iceberg flutuando ao longe no inverno nevado -->
    <g v-if="showIceberg" class="sea-iceberg" :transform="`translate(1040 151) scale(${sx} 1)`">
      <g class="iceberg-drift">
        <path d="M-24 0 L-15 -14 L-4 -9 L6 -21 L18 -10 L25 0 Z" fill="#e6f2ff" :opacity="0.9 - night * 0.45" />
        <path d="M6 -21 L11 0 L25 0 L18 -10 Z" fill="#9bc2e6" :opacity="0.75 - night * 0.35" />
        <ellipse cx="0" cy="0.6" rx="26" ry="1.1" fill="#ffffff" opacity="0.3" />
      </g>
    </g>

    <!-- Navio cargueiro/cruzeiro no horizonte (silhueta com fumaça de dia; fileira de luzes à noite) -->
    <g v-if="ship" :key="`sh${ship.id}`" class="sea-ship" :ref="(el) => play(el, ship!, () => (ship = null))" opacity="0">
      <g :transform="`scale(${sx * (ship.flip ? -1 : 1)} 1)`">
        <path d="M-24 0 L24 0 L28 -4.5 L-21 -4.5 Z" :fill="colors[1]" />
        <rect x="-15" y="-8.5" width="22" height="4" :fill="mixHex(colors[1], '#dde6f2', 0.45 * (1 - night * 0.7))" />
        <rect x="-8" y="-12" width="10" height="3.5" :fill="mixHex(colors[1], '#dde6f2', 0.55 * (1 - night * 0.7))" />
        <rect x="-4" y="-15.5" width="3.2" height="3.5" fill="#c0473f" :opacity="1 - night * 0.65" />
        <g v-if="night < 0.7" transform="translate(-2.4 -16.5)" opacity="0.35">
          <circle v-for="k in 3" :key="k" class="chimney-puff" :r="1 + k * 0.5" fill="#eef3ff" :style="{ '--dx': '-10px', animationDelay: `-${k * 1.4}s` }" />
        </g>
        <!-- Luzes do navio no horizonte à noite -->
        <g v-if="night > 0.25" :opacity="Math.min(1, (night - 0.25) * 1.7)">
          <rect v-for="lx in [-13, -8.5, -4, 0.5, 5, 10, 15]" :key="lx" :x="lx" y="-6.8" width="2.2" height="1.2" rx="0.3" fill="#ffe49e" />
          <circle cx="24" cy="-5.2" r="0.85" fill="#ffffff" />
          <circle cx="-20" cy="-5.2" r="0.85" fill="#ff5a5a" />
        </g>
      </g>
    </g>

    <!-- Barco à vela diurno -->
    <g v-if="boat" :key="`bt${boat.id}`" class="sea-boat" :ref="(el) => play(el, boat!, () => (boat = null))" opacity="0">
      <g :transform="`scale(${sx * (boat.flip ? -1 : 1)} 1)`">
        <g class="boat-rock">
          <path d="M-14 0 L14 0 L10 5 L-10 5 Z" :fill="colors[2]" />
          <line x1="0" y1="0" x2="0" y2="-30" :stroke="colors[2]" stroke-width="1.2" />
          <path d="M1.5 -2 L1.5 -30 L14 -2 Z" fill="#f3efe4" :opacity="1 - night * 0.75" />
          <path d="M-1.5 -4 L-1.5 -25 L-12 -4 Z" fill="#f3efe4" :opacity="0.85 - night * 0.65" />
        </g>
      </g>
    </g>
  </template>

  <!-- ==================== MID: Bóia, Pesqueiro Noturno, Golfinhos, Baleia, Submarino e Navio Fantasma ==================== -->
  <template v-if="part === 'mid'">
    <!-- Bóia luminosa marítima balançando nas ondas -->
    <g class="sea-buoy" :transform="`translate(${buoy.x} ${buoy.y}) scale(${sx} 1)`">
      <g class="buoy-bob">
        <path d="M-3.6 0 L-2.4 -4.5 L2.4 -4.5 L3.6 0 Z" fill="#c9463d" :opacity="1 - night * 0.65" />
        <path d="M-2 -4.5 L0 -10.5 L2 -4.5" fill="none" :stroke="lighter" stroke-width="0.65" />
        <circle cx="0" cy="-11" r="1.15" :fill="night > 0.25 ? '#ff5a5a' : '#e6a64d'" />
        <g v-if="night > 0.22" class="buoy-light" :opacity="Math.min(1, (night - 0.22) * 1.8)">
          <circle cx="0" cy="-11" r="4.5" fill="#ff5a5a" fill-opacity="0.28" />
          <circle cx="0" cy="-11" r="1.35" fill="#ff7373" />
          <ellipse cx="0" cy="3" rx="4.5" ry="0.9" fill="#ff5a5a" fill-opacity="0.24" />
        </g>
      </g>
    </g>

    <!-- Barco pesqueiro noturno com lanterna quente na proa -->
    <g v-if="fisher" :key="`fi${fisher.id}`" class="sea-fisher" :ref="(el) => play(el, fisher!, () => (fisher = null))" opacity="0">
      <g :transform="`scale(${sx * (fisher.flip ? -1 : 1)} 1)`">
        <g class="boat-rock">
          <path d="M-12 0 L13 0 L10 3.6 L-9 3.6 Z" :fill="colors[2]" />
          <rect x="-5" y="-5" width="7" height="5" rx="0.6" :fill="colors[2]" />
          <rect x="-3.4" y="-3.8" width="3.8" height="2" rx="0.3" fill="#ffe194" opacity="0.88" />
          <line x1="9" y1="0" x2="11" y2="-6.5" :stroke="colors[2]" stroke-width="0.7" />
          <circle cx="11.2" cy="-6.2" r="1.2" fill="#fff2bf" />
          <circle cx="11.2" cy="-6.2" r="6" fill="#ffe194" opacity="0.24" />
          <ellipse cx="10" cy="4.8" rx="8" ry="1.2" fill="#ffe194" opacity="0.22" />
        </g>
      </g>
    </g>

    <!-- Navio fantasma / galeão translúcido na neblina -->
    <g v-if="ghostShip" :key="`gh${ghostShip.id}`" class="sea-ghostship" :ref="(el) => play(el, ghostShip!, () => (ghostShip = null))" opacity="0">
      <g :transform="`scale(${sx * (ghostShip.flip ? -1 : 1)} 1)`" opacity="0.58">
        <g class="boat-rock">
          <path d="M-20 0 L20 0 L15 5 L-16 5 Z" fill="#8ef0e8" fill-opacity="0.45" />
          <path d="M-16 0 L-19 -6 L-12 -5 L-12 0 Z M15 0 L24 -5 L17 0 Z" fill="#8ef0e8" fill-opacity="0.42" />
          <line v-for="mx in [-10, 0, 10]" :key="mx" :x1="mx" y1="0" :x2="mx" :y2="mx === 0 ? -30 : -23" stroke="#b6fff8" stroke-width="0.9" />
          <path d="M-10 -21 Q-3 -14 -10 -5 Z M0 -28 Q10 -18 0 -6 Z M10 -21 Q17 -14 10 -6 Z" fill="#a8fff7" fill-opacity="0.38" />
          <circle cx="0" cy="-12" r="16" fill="#6ef7eb" fill-opacity="0.12" />
        </g>
      </g>
    </g>

    <!-- Cardume de 3 golfinhos saltando em sequência -->
    <g v-if="dolphins" :key="`dl${dolphins.id}`" class="sea-dolphins" :transform="`translate(${dolphins.x} ${dolphins.y}) scale(${sx * (dolphins.dir ?? 1)} 1)`">
      <g v-for="(dx, k) in [0, 26, 52]" :key="k" :transform="`translate(${dx} ${k % 2})`">
        <path
          class="dolphin"
          :style="{ animationDelay: `${k * 0.42}s` }"
          d="M-8 0 Q-1 -5 7 -1 Q10 0 12 1.2 Q6 2.5 -4 1.5 L-9 3.6 L-7.5 1 L-10 -1.4 Z"
          :fill="mixHex(colors[1], '#7398b5', 0.45 * (1 - night * 0.6))"
          v-finished="() => k === 2 && (dolphins = null)"
        />
        <ellipse
          class="dolphin-ring"
          :style="{ animationDelay: `${k * 0.42 + 0.95}s` }"
          cx="22"
          cy="2"
          rx="7"
          ry="1.6"
          fill="none"
          stroke="#eef6ff"
          stroke-width="0.7"
        />
      </g>
    </g>

    <!-- Baleia saltando com borrifo e respingos -->
    <g v-if="whale" :key="`wh${whale.id}`" class="sea-whale" :transform="`translate(${whale.x} ${whale.y}) scale(${sx} 1)`">
      <path class="whale-spout" d="M-18 0 Q-20 -18 -26 -24 M-18 0 Q-16 -18 -10 -24" fill="none" stroke="#eef6ff" stroke-width="1.2" stroke-linecap="round" />
      <path class="whale" d="M-30 0 Q-10 -16 16 -7 Q26 -4 30 3 L22 2 Q0 8 -30 0 Z M-30 0 L-40 -9 L-36 0 L-41 7 Z" :fill="colors[0]" v-finished="() => (whale = null)" />
      <g class="splash" :fill="night > 0.5 ? '#9fb0d8' : '#ffffff'">
        <circle v-for="k in 7" :key="k" :cx="(k - 4) * 6" :cy="-2 - (k % 3) * 3" r="1.6" />
      </g>
    </g>

    <!-- Periscópio de submarino (easter egg muito raro) -->
    <g v-if="submarine" :key="`sb${submarine.id}`" class="sea-submarine" :transform="`translate(${submarine.x} ${submarine.y}) scale(${sx} 1)`">
      <g class="sub-rise" v-finished="() => (submarine = null)">
        <rect x="-1.1" y="-12" width="2.2" height="14" rx="0.6" :fill="colors[2]" />
        <g class="sub-head">
          <rect x="-1.2" y="-13.4" width="4.4" height="2.2" rx="0.6" :fill="colors[2]" />
          <circle cx="2.9" cy="-12.3" r="0.65" :fill="night > 0.3 ? '#64f0ff' : '#d6e6f5'" />
        </g>
      </g>
      <ellipse class="sub-ripple" cx="0" cy="1.2" rx="10" ry="1.8" fill="none" stroke="#eef6ff" stroke-width="0.7" />
    </g>
  </template>

  <!-- ==================== FRONT: Bioluminescência nas ondas e espuma de arrebentação ==================== -->
  <template v-if="part === 'front'">
    <!-- Bioluminescência azul-ciano cintilando nas cristas das ondas da frente (noite de verão ou debug) -->
    <g v-if="showBiolum" class="sea-biolum" :opacity="forcedBiolum ? 0.9 : Math.min(0.85, (night - 0.6) * 2)">
      <rect
        v-for="(s, i) in bioSparks"
        :key="i"
        class="bio-spark"
        :x="s.x"
        :y="s.y"
        :width="s.w"
        height="1.6"
        rx="0.8"
        fill="#4ef3ff"
        :style="{ animationDuration: `${s.duration}s`, animationDelay: `-${s.delay}s` }"
      />
    </g>
  </template>
</template>

<style scoped>
.beam {
  transform-box: view-box;
  transform-origin: 0 -34px;
}
.chimney-puff {
  opacity: 0;
  animation: smoke-up 4.8s ease-out infinite;
}
@keyframes smoke-up {
  0% {
    transform: translate(0, 0) scale(0.5);
    opacity: 0;
  }
  20% {
    opacity: 0.75;
  }
  100% {
    transform: translate(var(--dx), -18px) scale(1.6);
    opacity: 0;
  }
}
.docked-boat {
  transform-box: fill-box;
  transform-origin: center;
  animation: bob 3.8s ease-in-out infinite alternate;
}
.boat-rock {
  transform-box: fill-box;
  transform-origin: bottom center;
  animation: rock 4.4s ease-in-out infinite alternate;
}
@keyframes bob {
  from {
    transform: translate(68px, 2.5px) rotate(-2.5deg);
  }
  to {
    transform: translate(68px, 3.8px) rotate(2.5deg);
  }
}
@keyframes rock {
  from {
    transform: translateY(-0.8px) rotate(-2deg);
  }
  to {
    transform: translateY(0.8px) rotate(2deg);
  }
}
.buoy-bob {
  transform-box: fill-box;
  transform-origin: bottom center;
  animation: buoy 3.2s ease-in-out infinite alternate;
}
@keyframes buoy {
  from {
    transform: translateY(-1.2px) rotate(-6deg);
  }
  to {
    transform: translateY(1.2px) rotate(6deg);
  }
}
.buoy-light {
  animation: buoy-blink 2.4s steps(1) infinite;
}
.pier-lamp.waiting,
.pier-lamp.working {
  animation: pier-pulse 2s ease-in-out infinite;
}
@keyframes pier-pulse {
  0%,
  100% {
    opacity: 1;
  }
  50% {
    opacity: 0.32;
  }
}
@keyframes buoy-blink {
  0%,
  45% {
    opacity: 1;
  }
  50%,
  100% {
    opacity: 0.12;
  }
}
.shore-foam {
  animation: shore-pulse 4.5s ease-in-out infinite alternate;
}
@keyframes shore-pulse {
  from {
    transform: scaleX(0.92);
    opacity: 0.16;
  }
  to {
    transform: scaleX(1.06);
    opacity: 0.42;
  }
}
.iceberg-drift {
  animation: ice-drift 36s ease-in-out infinite alternate;
}
@keyframes ice-drift {
  from {
    transform: translateX(-18px);
  }
  to {
    transform: translateX(18px);
  }
}
.dolphin {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: dolphin-arc 1.35s ease-in-out forwards;
}
@keyframes dolphin-arc {
  0% {
    transform: translate(0, 6px) rotate(-32deg);
    opacity: 0;
  }
  15% {
    opacity: 0.95;
  }
  50% {
    transform: translate(11px, -13px) rotate(0deg);
    opacity: 1;
  }
  88% {
    opacity: 0.9;
  }
  100% {
    transform: translate(22px, 6px) rotate(36deg);
    opacity: 0;
  }
}
.dolphin-ring {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: d-ring 1.4s ease-out forwards;
}
@keyframes d-ring {
  0% {
    transform: scale(0.2);
    opacity: 0.65;
  }
  100% {
    transform: scale(1.9);
    opacity: 0;
  }
}
.whale {
  transform-box: fill-box;
  transform-origin: center;
  animation: breach 3.2s ease-in-out forwards;
}
@keyframes breach {
  0% {
    transform: translate(-30px, 34px) rotate(-35deg);
  }
  45% {
    transform: translate(0, -16px) rotate(-8deg);
  }
  100% {
    transform: translate(34px, 40px) rotate(40deg);
  }
}
.whale-spout {
  opacity: 0;
  animation: spout 1.6s ease-out forwards;
}
@keyframes spout {
  0% {
    opacity: 0;
    transform: translateY(6px) scaleY(0.2);
  }
  30% {
    opacity: 0.7;
  }
  100% {
    opacity: 0;
    transform: translateY(-6px) scaleY(1.1);
  }
}
.splash {
  opacity: 0;
  animation: splash 3.2s ease-out forwards;
}
@keyframes splash {
  0%,
  10% {
    opacity: 0;
    transform: translateY(6px);
  }
  20% {
    opacity: 0.9;
  }
  45% {
    opacity: 0;
    transform: translateY(-8px);
  }
  80% {
    opacity: 0;
  }
  88% {
    opacity: 0.9;
    transform: translate(34px, -6px);
  }
  100% {
    opacity: 0;
    transform: translate(34px, -12px);
  }
}
.sub-rise {
  opacity: 0;
  animation: sub-mission 7.5s ease-in-out forwards;
}
@keyframes sub-mission {
  0% {
    transform: translateY(14px);
    opacity: 0;
  }
  16%,
  80% {
    transform: translateY(0);
    opacity: 1;
  }
  100% {
    transform: translateY(14px);
    opacity: 0;
  }
}
.sub-head {
  transform-box: fill-box;
  transform-origin: 0 -12px;
  animation: sub-scan 7.5s ease-in-out forwards;
}
@keyframes sub-scan {
  0%,
  25% {
    transform: scaleX(1);
  }
  45%,
  65% {
    transform: scaleX(-1);
  }
  80%,
  100% {
    transform: scaleX(1);
  }
}
.sub-ripple {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: sub-ring 2.6s ease-out 3;
}
@keyframes sub-ring {
  0% {
    transform: scale(0.3);
    opacity: 0.6;
  }
  100% {
    transform: scale(2);
    opacity: 0;
  }
}
.bio-spark {
  opacity: 0;
  animation: bio-glow ease-in-out infinite;
}
@keyframes bio-glow {
  0%,
  100% {
    opacity: 0.08;
  }
  50% {
    opacity: 0.78;
  }
}
@media (prefers-reduced-motion: reduce) {
  .beam,
  .chimney-puff,
  .docked-boat,
  .boat-rock,
  .buoy-bob,
  .buoy-light,
  .shore-foam,
  .iceberg-drift,
  .bio-spark {
    animation: none;
  }
}
:root.deskweb-reduce-motion .beam,
:root.deskweb-reduce-motion .chimney-puff,
:root.deskweb-reduce-motion .docked-boat,
:root.deskweb-reduce-motion .boat-rock,
:root.deskweb-reduce-motion .buoy-bob,
:root.deskweb-reduce-motion .buoy-light,
:root.deskweb-reduce-motion .shore-foam,
:root.deskweb-reduce-motion .iceberg-drift,
:root.deskweb-reduce-motion .bio-spark {
  animation: none;
}
</style>
