<script setup lang="ts">
// Vida e cenário do Lago (SVG 1440×340):
// `back`: margem oposta (pedras, pinheiros, arbustos sazonais), cabana à beira do lago (CPU -> chaminé) e neblina matinal.
// `mid`:  reflexos na água, bordas de gelo (inverno), deck de madeira com barco amarrado e lampião (Agentes),
//         nenúfares (primavera/verão) / folhas flutuando (outono), patos, cisne, barco a remo e garça.
// `front`: peixe saltando com ondinhas, moldura de pedras e juncos/taboas nos cantos, libélulas (dia) e vaga-lumes (noite).
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { LAKE_SHORE } from './landscapes'
import type { CityAgentState, Moments, Season } from './life'
import { useRecurring } from './recurring'
import { mixHex } from './scene'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  snowy: boolean
  fog: number
  width: number
  paused: boolean
  often?: boolean
  /** CPU (0..100): controla a fumaça e o brilho da cabana à beira do lago. */
  cpu?: number | null
  /** Rede (0..1): aumenta a frequência de barcos/patos e a quantidade de libélulas/vaga-lumes. */
  traffic?: number
  /** Agentes IA: 'working' acende o lampião do deck em amarelo quente; 'waiting' pulsa em âmbar. */
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const uid = Math.random().toString(36).slice(2, 8)
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const wintry = computed(() => props.snowy || props.season === 'winter')
const between = (min: number, max: number) => min + Math.random() * (max - min)

const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 35) / 100)))
const hasCpuOverride = computed(() => props.cpu !== null && props.cpu !== undefined)
const trafficLevel = computed(() => Math.min(1, Math.max(0, props.traffic ?? 0.25)))

// ——— Caminhantes / nadadores / voadores ———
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

function flatWalk(y: number, length: number, duration: number, margin = 80): Omit<Walk, 'id'> {
  const toRight = Math.random() < 0.5
  const start = between(margin, 1440 - margin - length)
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return {
    frames: [0, 0.5, 1].map((t) => ({ x: from + (to - from) * t, y })),
    duration,
    flip: !toRight,
  }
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

// Patos nadando no lago (dia; mais frequentes com Rede alta)
const makeDucks = () => flatWalk(268, 620, 110)
const ducks = useWalker(
  () => props.part === 'mid' && day.value && !wintry.value,
  (first) => (first ? between(6, 22) : between(40, 110) * (1.3 - trafficLevel.value * 0.65)),
  makeDucks,
)

// Cisne deslizando suavemente
const makeSwan = () => flatWalk(242, 540, 120)
const swan = useWalker(
  () => props.part === 'mid' && (day.value || props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(35, 95) : between(130, 280)),
  makeSwan,
)

// Barco a remo / caiaque cruzando o lago (mais frequente com Rede alta ou agentes trabalhando)
const makeRowboat = () => flatWalk(232, 760, 88, 60)
const rowboat = useWalker(
  () => props.part === 'mid' && !wintry.value && (day.value || props.moments.dusk || props.agentState === 'working'),
  (first) => {
    const boost = props.agentState === 'working' ? 0.5 : 1.3 - trafficLevel.value * 0.7
    return (first ? between(25, 70) : between(95, 220)) * boost
  },
  makeRowboat,
)

// Garça em voo rasante sobre o lago
const makeHeron = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const [from, to] = toRight ? [90, 1340] : [1340, 90]
  return {
    frames: [
      { x: from, y: 172 },
      { x: from + (to - from) * 0.35, y: 186 },
      { x: from + (to - from) * 0.7, y: 178 },
      { x: to, y: 164 },
    ],
    duration: 28,
    flip: !toRight,
  }
}
const heron = useWalker(
  () => props.part === 'mid' && (props.moments.dawn || day.value || props.moments.dusk),
  (first) => (first ? between(45, 110) : between(150, 320)),
  makeHeron,
)

// Peixe saltando com ondinhas (front)
const fish = ref<{ id: number; x: number; y: number } | null>(null)
let fishId = 0
const spawnFish = () => {
  fish.value = { id: ++fishId, x: between(240, 1120), y: between(246, 304) }
}
useRecurring(
  () => props.part === 'front' && !wintry.value && !props.paused,
  (first) => (props.often ? between(3, 6) : first ? between(14, 42) : between(28, 84)),
  () => {
    if (!fish.value) spawnFish()
  },
)

// Triggers manuais do menu de debug
const manualFireflies = ref(false)
const manualDragonflies = ref(false)
let manualId = 9000
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    if (kind === 'ducks' && props.part === 'mid') ducks.value = { ...makeDucks(), duration: 60, id: ++manualId }
    else if (kind === 'swan' && props.part === 'mid') swan.value = { ...makeSwan(), duration: 65, id: ++manualId }
    else if (kind === 'rowboat' && props.part === 'mid') rowboat.value = { ...makeRowboat(), duration: 48, id: ++manualId }
    else if (kind === 'heron' && props.part === 'mid') heron.value = { ...makeHeron(), duration: 22, id: ++manualId }
    else if (kind === 'fish' && props.part === 'front') spawnFish()
    else if (kind === 'fireflies' && props.part === 'front') {
      manualFireflies.value = true
      window.setTimeout(() => (manualFireflies.value = false), 35_000)
    } else if (kind === 'dragonfly' && props.part === 'front') {
      manualDragonflies.value = true
      window.setTimeout(() => (manualDragonflies.value = false), 30_000)
    }
  },
)

// ——— Margem oposta (back): terreno, pinheiros e cabana ———
const shoreEarth = computed(() =>
  wintry.value
    ? mixHex(props.colors[1], '#e6eff8', 0.72 * (1 - props.night * 0.45))
    : mixHex(props.colors[1], props.season === 'autumn' ? '#7b5c3c' : '#3a5738', 0.65 * (1 - props.night * 0.72)),
)
const shorePineColor = computed(() =>
  mixHex(props.colors[1], props.season === 'autumn' ? '#8c5a2c' : props.season === 'winter' ? '#3a5261' : '#244530', 0.68 * (1 - props.night * 0.7)),
)
const shorePines = [62, 95, 134, 178, 224, 345, 392, 446, 520, 610, 740, 825, 912, 990, 1055, 1245, 1310, 1378].map((x, i) => ({
  x,
  h: 16 + (i % 4) * 6,
  w: 10 + (i % 3) * 3,
  autumn: props.season === 'autumn' && i % 3 === 1,
}))
const autumnTreeColor = computed(() => mixHex(props.colors[1], '#c97630', 0.75 * (1 - props.night * 0.7)))

const cabin = { x: 288, y: LAKE_SHORE - 1 }
const cabinWall = computed(() => mixHex(props.colors[1], '#8f5e3b', 0.74 * (1 - props.night * 0.76)))
const cabinRoof = computed(() => mixHex(props.colors[1], '#462c20', 0.74 * (1 - props.night * 0.74)))
const cabinPuffs = Array.from({ length: 4 }, (_, k) => ({ r: 1 + k * 0.5 }))
const cabinSmokeOpacity = computed(() => {
  if (!hasCpuOverride.value) return wintry.value || props.night > 0.45 ? 0.62 : 0.34
  if (cpuLoad.value <= 0) return wintry.value ? 0.16 : 0
  const base = wintry.value ? 0.28 : props.night > 0.45 ? 0.22 : 0.14
  return Number(Math.min(0.95, base + cpuLoad.value * 0.74).toFixed(2))
})
const cabinSmokeDuration = computed(() => Number((6.4 - cpuLoad.value * 3.4).toFixed(2)))

const mistOpacity = computed(() => {
  if (props.fog > 0.15) return Math.min(0.82, 0.34 + props.fog * 0.52)
  if (props.moments.dawn) return props.season === 'autumn' ? 0.68 : 0.52
  if (props.season === 'autumn' && props.night > 0.4) return 0.28
  return 0
})

// ——— Deck de madeira saindo da margem direita, barco amarrado e lampião (mid) ———
const dock = { x: 1440, y: 242 }
const dockWood = computed(() => mixHex(props.colors[2], '#6e4a30', 0.7 * (1 - props.night * 0.7)))
const dockDark = computed(() => mixHex(dockWood.value, '#1d120a', 0.45))
const dockBankColor = computed(() =>
  wintry.value
    ? mixHex(props.colors[1], '#dce8f5', 0.72 * (1 - props.night * 0.42))
    : mixHex(props.colors[1], props.season === 'autumn' ? '#6e5236' : '#355234', 0.65 * (1 - props.night * 0.7)),
)
const dockLampOn = computed(() => props.night > 0.2 || props.fog > 0.35 || props.agentState === 'working' || props.agentState === 'waiting')
const dockLampColor = computed(() => (props.agentState === 'waiting' ? '#ffb340' : '#ffe294'))

// Nenúfares (primavera/verão) e folhas flutuando (outono)
const lilyPads = [
  { x: 165, y: 248, r: 8, flower: '#f7b2c4' },
  { x: 192, y: 256, r: 6.5, flower: null },
  { x: 222, y: 242, r: 7, flower: '#fff6e0' },
  { x: 1218, y: 266, r: 7.5, flower: '#fff6e0' },
  { x: 1252, y: 258, r: 6.5, flower: '#f7b2c4' },
]
const autumnLeaves = [
  { x: 185, y: 234, c: '#d17b32' },
  { x: 340, y: 252, c: '#c04f2f' },
  { x: 580, y: 226, c: '#dba43b' },
  { x: 890, y: 248, c: '#d17b32' },
  { x: 1110, y: 264, c: '#c04f2f' },
]

// ——— Moldura de primeiro plano: juncos/taboas, libélulas e vaga-lumes ———
const reedColor = computed(() => {
  const base = props.season === 'autumn' ? '#9e7c3c' : wintry.value ? '#7c8b96' : '#2a5734'
  return mixHex(props.colors[2], base, 0.65 * (1 - props.night * 0.68))
})
const cattailColor = computed(() => mixHex(props.colors[2], '#593622', 0.72 * (1 - props.night * 0.65)))
const leftReeds = [14, 28, 44, 62, 82, 102, 122].map((x, i) => ({
  x,
  h: 44 + (i % 3) * 14,
  lean: -4 + (i % 4) * 3,
  cattail: i % 2 === 1,
  delay: i * 0.45,
}))
const rightReeds = [1318, 1338, 1358, 1378, 1398, 1416, 1430].map((x, i) => ({
  x,
  h: 42 + ((i + 1) % 3) * 14,
  lean: 4 - (i % 4) * 3,
  cattail: i % 2 === 0,
  delay: i * 0.5,
}))
const reedSway = computed(() => `${(2.2 + props.wind * 8.5).toFixed(1)}deg`)

// Libélulas de dia (primavera/verão)
const ALL_DRAGONFLIES = [
  { x: 145, y: 278, dur: 6.2, delay: 0 },
  { x: 235, y: 292, dur: 7.4, delay: 1.8 },
  { x: 1215, y: 282, dur: 6.8, delay: 0.9 },
  { x: 1295, y: 296, dur: 7.9, delay: 2.5 },
]
const dragonflies = computed(() => {
  const active =
    manualDragonflies.value ||
    (day.value && (props.season === 'spring' || props.season === 'summer') && !props.snowy)
  if (!active) return []
  const count = manualDragonflies.value ? 4 : Math.max(1, Math.round(1 + trafficLevel.value * 3))
  return ALL_DRAGONFLIES.slice(0, count)
})

// Vaga-lumes na margem à noite (primavera/verão)
const ALL_FIREFLIES = Array.from({ length: 18 }, (_, i) => {
  const leftSide = i % 2 === 0
  const x = leftSide ? 36 + ((i * 37) % 240) : 1160 + ((i * 41) % 240)
  const y = 216 + ((i * 29) % 88)
  return { x, y, r: 0.95 + (i % 3) * 0.3, dur: 3.6 + (i % 4) * 0.85, delay: (i * 0.67) % 4.8 }
})
const fireflies = computed(() => {
  if (!manualFireflies.value && (props.night < 0.42 || props.season === 'winter' || props.snowy || props.season === 'autumn')) return []
  const base = props.season === 'summer' ? 8 : 5
  const count = manualFireflies.value ? 18 : Math.min(18, Math.round(base + trafficLevel.value * 10))
  return ALL_FIREFLIES.slice(0, count)
})
</script>

<template>
  <!-- ========== BACK (margem oposta + cabana + neblina) ========== -->
  <template v-if="part === 'back'">
    <!-- Faixa de margem separando claramente a montanha da água -->
    <path
      class="lake-shore-bank"
      :d="`M0 ${LAKE_SHORE} L0 ${LAKE_SHORE - 4} Q180 ${LAKE_SHORE - 7} 360 ${LAKE_SHORE - 3} Q620 ${LAKE_SHORE - 6} 900 ${LAKE_SHORE - 3} Q1180 ${LAKE_SHORE - 7} 1440 ${LAKE_SHORE - 4} L1440 ${LAKE_SHORE} Z`"
      :fill="shoreEarth"
    />

    <!-- Pinheiros e árvores sazonais na margem oposta -->
    <g
      v-for="(p, i) in shorePines"
      :key="`sp-${i}`"
      :transform="`translate(${p.x} ${LAKE_SHORE - 2}) scale(${sx} 1)`"
    >
      <path
        :d="`M${-p.w / 2} 0 L${-p.w * 0.2} ${-p.h * 0.42} L${-p.w * 0.38} ${-p.h * 0.42} L0 ${-p.h} L${p.w * 0.38} ${-p.h * 0.42} L${p.w * 0.2} ${-p.h * 0.42} L${p.w / 2} 0 Z`"
        :fill="p.autumn ? autumnTreeColor : shorePineColor"
      />
      <path
        v-if="wintry"
        :d="`M${-p.w * 0.25} ${-p.h * 0.52} L0 ${-p.h} L${p.w * 0.25} ${-p.h * 0.52} L0 ${-p.h * 0.62} Z`"
        fill="#eef5ff"
        :opacity="0.82 * (1 - night * 0.42)"
      />
    </g>

    <!-- Cabana à beira do lago (CPU controla fumaça da chaminé) -->
    <g class="lake-cabin" :transform="`translate(${cabin.x} ${cabin.y}) scale(${sx * 1.15} 1.15)`">
      <defs>
        <radialGradient :id="`lcab-glow-${uid}`">
          <stop offset="0" stop-color="#ffe094" stop-opacity="0.68" />
          <stop offset="0.55" stop-color="#ffbb5c" stop-opacity="0.2" />
          <stop offset="1" stop-color="#ffbb5c" stop-opacity="0" />
        </radialGradient>
      </defs>
      <circle v-if="night > 0.22" cx="-2" cy="-6" r="14" :fill="`url(#lcab-glow-${uid})`" :opacity="dark * 0.72" />
      <!-- Fumaça da chaminé (CPU) -->
      <g class="lake-cabin-smoke" :opacity="cabinSmokeOpacity" transform="translate(6.2 -17.5)">
        <circle
          v-for="(p, k) in cabinPuffs"
          :key="k"
          class="steam-puff"
          :r="(p.r * (0.85 + cpuLoad * 0.45)).toFixed(2)"
          :fill="night > 0.5 ? '#a2acc2' : '#eef2f7'"
          :style="{
            '--dx': `${(5 + wind * 18).toFixed(1)}px`,
            animationDuration: `${cabinSmokeDuration}s`,
            animationDelay: `-${((k / cabinPuffs.length) * cabinSmokeDuration).toFixed(2)}s`,
          }"
        />
      </g>
      <rect x="4.8" y="-17.5" width="2.8" height="6" :fill="cabinRoof" />
      <rect x="-9.5" y="-9.5" width="19" height="9.5" :fill="cabinWall" />
      <path d="M-12 -9 L0 -16.8 L12 -9 Z" :fill="cabinRoof" />
      <path v-if="wintry" d="M-11.5 -9.1 L0 -16.8 L11.5 -9.1 L9.8 -9.1 L0 -15.4 L-9.8 -9.1 Z" fill="#f3f8ff" :opacity="0.92 * (1 - night * 0.4)" />
      <rect x="3" y="-6.2" width="3.4" height="6.2" :fill="cabinRoof" />
      <rect x="-6.4" y="-6.8" width="5.4" height="3.8" rx="0.3" :fill="night > 0.22 ? '#ffe39a' : '#c6dfee'" :opacity="night > 0.22 ? 0.96 : 0.65" />
      <line x1="-3.7" y1="-6.8" x2="-3.7" y2="-3" :stroke="cabinRoof" stroke-width="0.4" />
    </g>

    <!-- Neblina baixa sobre o espelho d'água -->
    <g v-if="mistOpacity > 0" class="mist" :style="{ opacity: mistOpacity }">
      <defs>
        <radialGradient :id="`lmist-${uid}`">
          <stop offset="0" stop-color="#ffffff" stop-opacity="0.68" />
          <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
        </radialGradient>
      </defs>
      <ellipse v-for="mx in [240, 620, 1020, 1300]" :key="mx" :cx="mx" :cy="LAKE_SHORE + 4" rx="220" ry="13" :fill="`url(#lmist-${uid})`" />
    </g>
  </template>

  <!-- ========== MID (reflexos, gelo, deck, nenúfares e fauna aquática) ========== -->
  <template v-else-if="part === 'mid'">
    <!-- Reflexo dourado da janela da cabana na água à noite -->
    <g v-if="night > 0.22" class="cabin-water-reflection" :opacity="dark * 0.62">
      <rect :x="cabin.x - 10 * sx" :y="LAKE_SHORE + 5" :width="14 * sx" height="1.6" rx="0.8" fill="#ffe094" />
      <rect :x="cabin.x - 13 * sx" :y="LAKE_SHORE + 11" :width="19 * sx" height="1.4" rx="0.7" fill="#ffd478" opacity="0.75" />
      <rect :x="cabin.x - 8 * sx" :y="LAKE_SHORE + 18" :width="11 * sx" height="1.2" rx="0.6" fill="#ffd478" opacity="0.45" />
    </g>

    <!-- Bordas parcialmente congeladas no inverno -->
    <g v-if="wintry" class="lake-ice" :opacity="0.58 * (1 - night * 0.35)">
      <path d="M0 200 L260 200 Q210 212 135 215 Q68 220 0 226 Z" fill="#d9ecfa" />
      <path d="M1440 200 L1140 200 Q1200 210 1295 216 Q1375 222 1440 228 Z" fill="#d9ecfa" />
      <path d="M0 302 Q90 298 165 312 Q95 328 0 340 Z" fill="#cbe2f5" opacity="0.7" />
      <path d="M1440 298 Q1350 296 1270 314 Q1345 330 1440 340 Z" fill="#cbe2f5" opacity="0.7" />
    </g>

    <!-- Nenúfares / vitórias-régias (primavera/verão) -->
    <g v-if="!wintry && season !== 'autumn'" class="lake-lilies" :opacity="1 - night * 0.55">
      <g v-for="(l, i) in lilyPads" :key="`lp-${i}`" :transform="`translate(${l.x} ${l.y}) scale(${sx} 1)`">
        <path :d="`M0 0 L${l.r} -1 A${l.r} ${l.r * 0.42} 0 1 1 ${l.r * 0.85} -2.2 Z`" fill="#2d6e46" />
        <g v-if="l.flower" transform="translate(-1.5 -1.4)">
          <circle r="1.8" :fill="l.flower" />
          <circle r="0.7" fill="#ffe066" />
        </g>
      </g>
    </g>

    <!-- Folhas de outono flutuando na água -->
    <g v-if="season === 'autumn' && !snowy" class="lake-autumn-leaves" :opacity="1 - night * 0.6">
      <ellipse
        v-for="(lf, i) in autumnLeaves"
        :key="`al-${i}`"
        :cx="lf.x"
        :cy="lf.y"
        :rx="3.2 * sx"
        ry="1.1"
        :fill="lf.c"
      />
    </g>

    <!-- Deck / píer de madeira saindo da margem direita + barco amarrado + lampião (Agentes IA) -->
    <g class="lake-dock" :transform="`translate(${dock.x} ${dock.y}) scale(${sx} 1)`">
      <defs>
        <radialGradient :id="`dock-glow-${uid}`">
          <stop offset="0" :stop-color="dockLampColor" stop-opacity="0.76" />
          <stop offset="0.55" :stop-color="dockLampColor" stop-opacity="0.22" />
          <stop offset="1" :stop-color="dockLampColor" stop-opacity="0" />
        </radialGradient>
      </defs>

      <!-- Ponta de terra/margem direita onde o píer nasce -->
      <path d="M2 -18 Q-36 -14 -56 2 Q-48 16 -24 22 L2 24 Z" :fill="dockBankColor" />
      <path d="M2 -10 Q-28 -6 -44 4 L2 14 Z" :fill="mixHex(dockBankColor, '#261d16', 0.35)" opacity="0.65" />

      <!-- Estacas do píer entrando na água -->
      <rect x="-126" y="1" width="2.8" height="14" :fill="dockDark" />
      <rect x="-96" y="1" width="2.8" height="13" :fill="dockDark" />
      <rect x="-66" y="1" width="2.8" height="12" :fill="dockDark" />
      <rect x="-38" y="1" width="2.8" height="10" :fill="dockDark" />
      <!-- Tábuas do píer avançando da margem direita para dentro do lago -->
      <rect x="-132" y="-3" width="134" height="5" rx="0.7" :fill="dockWood" />
      <line x1="-132" y1="2" x2="2" y2="2" :stroke="dockDark" stroke-width="1" />
      <rect v-if="wintry" x="-131" y="-3.8" width="133" height="1.5" rx="0.5" fill="#eff6ff" :opacity="0.88 * (1 - night * 0.4)" />

      <!-- Poste e lampião na ponta esquerda do píer -->
      <rect x="-126" y="-20" width="1.8" height="18" :fill="dockDark" />
      <line x1="-126" y1="-19.5" x2="-131" y2="-19.5" :stroke="dockDark" stroke-width="1.1" />
      <g v-if="dockLampOn" class="dock-lamp" :class="agentState || 'idle'">
        <circle cx="-131" cy="-17.2" r="15" :fill="`url(#dock-glow-${uid})`" />
        <circle cx="-131" cy="-17.2" r="1.9" :fill="dockLampColor" />
        <!-- Reflexo do lampião na água -->
        <ellipse cx="-131" cy="16" rx="9" ry="1.9" :fill="dockLampColor" opacity="0.4" />
        <ellipse cx="-131" cy="24" rx="6" ry="1.3" :fill="dockLampColor" opacity="0.24" />
      </g>

      <!-- Barco a remo amarrado na ponta do píer -->
      <g class="moored-boat">
        <path d="M-15 0 Q0 4.8 15 0 L12 -4.2 L-12 -4.2 Z" :fill="mixHex(dockWood, '#a85a3a', 0.45)" />
        <line x1="13" y1="-3.2" x2="27" y2="-10" :stroke="dockDark" stroke-width="0.65" opacity="0.75" />
        <ellipse cx="0" cy="3.6" rx="15" ry="1.3" fill="#e6f5ff" opacity="0.24" />
      </g>
    </g>

    <!-- Patos nadando -->
    <g v-if="ducks" :key="ducks.id" class="lake-ducks" :ref="(el) => play(el, ducks!, () => (ducks = null))" opacity="0">
      <g :transform="`scale(${sx * (ducks.flip ? -1 : 1)} 1)`">
        <g v-for="(dx, i) in [0, -18, -32]" :key="i" :transform="`translate(${dx} ${i})`">
          <path d="M-10 1 L-28 1" stroke="#ffffff" stroke-opacity="0.22" stroke-width="0.8" />
          <ellipse cx="0" cy="-2" rx="6" ry="3" :fill="mixHex(colors[2], '#5a4a32', 0.45)" />
          <circle cx="5" cy="-6" r="2.2" :fill="i === 0 ? '#2f5d3a' : mixHex(colors[2], '#5a4a32', 0.45)" />
          <path d="M7 -6 L9.5 -5.4 L7 -4.8 Z" fill="#e0a040" />
        </g>
      </g>
    </g>

    <!-- Cisne branco deslizando -->
    <g v-if="swan" :key="swan.id" class="lake-swan" :ref="(el) => play(el, swan!, () => (swan = null))" opacity="0">
      <g :transform="`scale(${sx * (swan.flip ? -1 : 1)} 1)`">
        <path d="M-11 1.2 L-34 1.2" stroke="#eef7ff" stroke-opacity="0.26" stroke-width="0.9" />
        <ellipse cx="0" cy="-2.6" rx="8.5" ry="3.6" fill="#f2f4f7" :opacity="1 - night * 0.55" />
        <path d="M6 -3.5 Q9.5 -10 7.2 -13.5 Q5.6 -14.5 9 -13.2" fill="none" stroke="#f2f4f7" stroke-width="1.9" stroke-linecap="round" :opacity="1 - night * 0.55" />
        <path d="M8.8 -13.4 L11.4 -12.6 L8.8 -12.2 Z" fill="#e39232" />
      </g>
    </g>

    <!-- Barco a remo / caiaque cruzando o lago -->
    <g v-if="rowboat" :key="rowboat.id" class="lake-rowboat" :ref="(el) => play(el, rowboat!, () => (rowboat = null))" opacity="0">
      <g :transform="`scale(${sx * (rowboat.flip ? -1 : 1)} 1)`">
        <path d="M-16 1.8 L-42 1.8" stroke="#e6f5ff" stroke-opacity="0.24" stroke-width="0.9" />
        <path d="M-15 0 Q0 4 15 0 L12 -3.4 L-12 -3.4 Z" :fill="mixHex(colors[2], '#a64d36', 0.65 * (1 - night * 0.55))" />
        <!-- Remador -->
        <rect x="-1.6" y="-8.8" width="3.2" height="5.4" rx="1" :fill="colors[2]" />
        <circle cx="0" cy="-10.6" r="1.7" :fill="colors[2]" />
        <line class="oar" x1="0" y1="-6.4" x2="-7" y2="2" stroke="#d8c3a5" stroke-width="0.85" stroke-linecap="round" />
      </g>
    </g>

    <!-- Garça em voo rasante -->
    <g v-if="heron" :key="heron.id" class="lake-heron" :ref="(el) => play(el, heron!, () => (heron = null))" opacity="0">
      <g :transform="`scale(${sx * (heron.flip ? -1 : 1)} 1)`">
        <path class="heron-wings" d="M-12 0 Q-5 -7 0 -1 Q6 -7 13 0 Q6 -1.5 0 1 Q-6 -1.5 -12 0 Z" fill="#dfe7ee" :opacity="0.92 - night * 0.5" />
        <line x1="-10" y1="1.2" x2="-18" y2="2.2" stroke="#8a96a3" stroke-width="0.7" />
        <path d="M11 -0.6 L16 0" stroke="#e0a444" stroke-width="0.9" stroke-linecap="round" />
      </g>
    </g>
  </template>

  <!-- ========== FRONT (peixe, moldura de juncos/pedras, libélulas e vaga-lumes) ========== -->
  <template v-else>
    <!-- Peixe saltando com ondinhas -->
    <g v-if="fish" :key="fish.id" class="lake-fish" :transform="`translate(${fish.x} ${fish.y})`">
      <g :transform="`scale(${sx} 1)`">
        <ellipse class="fish" cx="0" cy="0" rx="4.2" ry="1.7" :fill="mixHex(colors[0], '#d4e2ee', 0.55)" />
        <ellipse v-for="k in 2" :key="k" class="ring" :class="`ring${k}`" cx="0" cy="1" rx="10" ry="2.2" fill="none" stroke="#ffffff" stroke-width="0.8" />
        <ellipse
          v-for="k in 2"
          :key="`b${k}`"
          class="ring"
          :class="`ring${k + 2}`"
          cx="28"
          cy="1"
          rx="10"
          ry="2.2"
          fill="none"
          stroke="#ffffff"
          stroke-width="0.8"
          @animationend="k === 2 && (fish = null)"
        />
      </g>
    </g>

    <!-- Moldura natural de pedras e juncos/taboas nos cantos esquerdo e direito -->
    <g class="lake-reeds-frame">
      <!-- Pedras na beira -->
      <g :fill="mixHex(colors[2], wintry ? '#c9d7e3' : '#4a4742', 0.55 * (1 - night * 0.65))">
        <ellipse cx="48" cy="336" :rx="36 * sx" ry="11" />
        <ellipse cx="102" cy="339" :rx="22 * sx" ry="7" />
        <ellipse cx="1392" cy="336" :rx="38 * sx" ry="11" />
        <ellipse cx="1334" cy="339" :rx="24 * sx" ry="7" />
      </g>
      <!-- Juncos e taboas esquerda -->
      <g v-for="(r, i) in leftReeds" :key="`lr-${i}`" :transform="`translate(${r.x} 340) scale(${sx} 1)`">
        <g class="reed-sway" :style="{ '--a': reedSway, animationDelay: `-${r.delay}s` }">
          <path :d="`M0 0 Q${r.lean * 0.5} ${-r.h * 0.5} ${r.lean} ${-r.h}`" fill="none" :stroke="reedColor" stroke-width="1.3" stroke-linecap="round" />
          <ellipse v-if="r.cattail" :cx="r.lean * 0.86" :cy="-r.h * 0.84" rx="1.6" ry="5" :fill="cattailColor" />
        </g>
      </g>
      <!-- Juncos e taboas direita -->
      <g v-for="(r, i) in rightReeds" :key="`rr-${i}`" :transform="`translate(${r.x} 340) scale(${sx} 1)`">
        <g class="reed-sway" :style="{ '--a': reedSway, animationDelay: `-${r.delay}s` }">
          <path :d="`M0 0 Q${r.lean * 0.5} ${-r.h * 0.5} ${r.lean} ${-r.h}`" fill="none" :stroke="reedColor" stroke-width="1.3" stroke-linecap="round" />
          <ellipse v-if="r.cattail" :cx="r.lean * 0.86" :cy="-r.h * 0.84" rx="1.6" ry="5" :fill="cattailColor" />
        </g>
      </g>
    </g>

    <!-- Libélulas planando perto dos juncos (dia, primavera/verão) -->
    <g v-if="dragonflies.length" class="lake-dragonflies">
      <g
        v-for="(df, i) in dragonflies"
        :key="`df-${i}`"
        :transform="`translate(${df.x} ${df.y}) scale(${sx} 1)`"
      >
        <g class="dragonfly" :style="{ animationDuration: `${df.dur}s`, animationDelay: `-${df.delay}s` }">
          <line x1="-3.2" y1="0" x2="3.2" y2="0" stroke="#4ac6d9" stroke-width="0.9" stroke-linecap="round" />
          <ellipse cx="0.5" cy="-1.6" rx="2.8" ry="0.7" fill="#e8fbff" opacity="0.7" />
          <ellipse cx="0.5" cy="1.6" rx="2.8" ry="0.7" fill="#e8fbff" opacity="0.7" />
        </g>
      </g>
    </g>

    <!-- Vaga-lumes na margem à noite (primavera/verão) -->
    <g v-if="fireflies.length" class="lake-fireflies">
      <g v-for="(ff, i) in fireflies" :key="`lff-${i}`" :transform="`translate(${ff.x} ${ff.y}) scale(${sx} 1)`">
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
.mist {
  transition: opacity 14s linear;
}
.mist ellipse {
  animation: lake-mist 44s ease-in-out infinite alternate;
}
@keyframes lake-mist {
  to {
    transform: translateX(52px);
  }
}
.steam-puff {
  opacity: 0;
  animation: lsteam-rise 5.4s ease-out infinite;
}
@keyframes lsteam-rise {
  0% {
    transform: translate(0, 0) scale(0.5);
    opacity: 0;
  }
  20% {
    opacity: 0.85;
  }
  100% {
    transform: translate(var(--dx), -20px) scale(1.65);
    opacity: 0;
  }
}
.dock-lamp.waiting {
  animation: lake-pulse 1.15s ease-in-out infinite;
}
@keyframes lake-pulse {
  50% {
    opacity: 0.28;
  }
}
.moored-boat {
  transform-box: fill-box;
  transform-origin: center;
  animation: boat-bob 4.4s ease-in-out infinite alternate;
}
@keyframes boat-bob {
  from {
    transform: translate(-154px, 9px) rotate(-1.6deg);
  }
  to {
    transform: translate(-154px, 7.6px) rotate(1.6deg);
  }
}
.oar {
  transform-box: fill-box;
  transform-origin: top right;
  animation: oar-stroke 1.8s ease-in-out infinite alternate;
}
@keyframes oar-stroke {
  from {
    transform: rotate(-18deg);
  }
  to {
    transform: rotate(18deg);
  }
}
.heron-wings {
  transform-box: fill-box;
  transform-origin: center;
  animation: heron-flap 1.4s ease-in-out infinite alternate;
}
@keyframes heron-flap {
  from {
    transform: scaleY(0.7);
  }
  to {
    transform: scaleY(1.22);
  }
}
.fish {
  transform-box: fill-box;
  transform-origin: center;
  animation: fish-jump 1.1s ease-in-out forwards;
}
@keyframes fish-jump {
  0% {
    transform: translate(0, 4px) rotate(-60deg);
    opacity: 0;
  }
  10% {
    opacity: 1;
  }
  50% {
    transform: translate(14px, -20px) rotate(0deg);
  }
  90% {
    opacity: 1;
  }
  100% {
    transform: translate(28px, 4px) rotate(60deg);
    opacity: 0;
  }
}
.ring {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: lake-ring 2.4s ease-out forwards;
}
.ring2 {
  animation-delay: 0.3s;
}
.ring3 {
  animation-delay: 1s;
}
.ring4 {
  animation-delay: 1.3s;
}
@keyframes lake-ring {
  0% {
    transform: scale(0.2);
    opacity: 0.7;
  }
  100% {
    transform: scale(1.8);
    opacity: 0;
  }
}
.reed-sway {
  transform-box: fill-box;
  transform-origin: bottom center;
  animation: reed-move 4.6s ease-in-out infinite alternate;
}
@keyframes reed-move {
  from {
    transform: rotate(calc(var(--a) * -0.4));
  }
  to {
    transform: rotate(var(--a));
  }
}
.dragonfly {
  animation: df-dart 6.8s ease-in-out infinite;
}
@keyframes df-dart {
  0%,
  100% {
    transform: translate(0, 0);
  }
  25% {
    transform: translate(18px, -10px);
  }
  55% {
    transform: translate(12px, -4px);
  }
  80% {
    transform: translate(-14px, -8px);
  }
}
.ff-dot {
  animation: lff-glow 4s ease-in-out infinite;
}
@keyframes lff-glow {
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
  .steam-puff,
  .dock-lamp,
  .moored-boat,
  .oar,
  .heron-wings,
  .reed-sway,
  .dragonfly,
  .ff-dot {
    animation: none;
  }
}
:root.deskweb-reduce-motion .mist ellipse,
:root.deskweb-reduce-motion .steam-puff,
:root.deskweb-reduce-motion .dock-lamp,
:root.deskweb-reduce-motion .moored-boat,
:root.deskweb-reduce-motion .oar,
:root.deskweb-reduce-motion .heron-wings,
:root.deskweb-reduce-motion .reed-sway,
:root.deskweb-reduce-motion .dragonfly,
:root.deskweb-reduce-motion .ff-dot {
  animation: none;
}
</style>
