<script setup lang="ts">
// Vida no céu, por cima da paisagem: águia (montanhas), pássaros em V ao entardecer (colinas),
// urubus circulando ao meio-dia (dunas), fogos no Réveillon (cidade), borboletas de dia (campo), folhas caindo no outono (floresta)
// e o OVNI, easter egg muito raro de qualquer paisagem à noite.
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import type { Landscape } from './landscapes'
import { makeBurst, type Burst, type Moments, type Season } from './life'
import { useRecurring } from './recurring'
import { NO_FESTIVE, type Festive } from './holidays'
import SkySanta from './SkySanta.vue'
import SkyBats from './SkyBats.vue'
import SkyUfo from './SkyUfo.vue'

const props = defineProps<{
  landscape: Landscape
  moments: Moments
  night: number
  season: Season
  newYear: boolean
  /** Datas comemorativas (Papai Noel na temporada de Natal). */
  festive?: Festive
  /** Hora da cena. */
  now?: Date
  /** Lua no céu (px), se estiver à vista. */
  moon?: { x: number; y: number } | null
  /** Chovendo ou nevando: bichos ficam quietos. */
  wet: boolean
  /** Rajada de vento (SkyScene): o bando é empurrado e desvia, depois volta ao rumo. */
  gust?: boolean
  /** Hora local (0 a 23). */
  hour?: number
  width: number
  height: number
  paused: boolean
  often?: boolean
  /** Em reunião com "Menos movimento": o OVNI não aparece sozinho. */
  calm?: boolean
  traffic?: number
  rareEvent?: RareEventTrigger | null
}>()

const between = (min: number, max: number) => min + Math.random() * (max - min)
const pace = (first: boolean, firstRange: [number, number], range: [number, number]) =>
  props.often ? between(3, 6) : first ? between(...firstRange) : between(...range)

interface Flight {
  id: number
  y: number
  toRight: boolean
  duration: number
}
function useFlight(active: () => boolean, firstRange: [number, number], range: [number, number], make: () => Omit<Flight, 'id'>) {
  const flight = ref<Flight | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused && !props.wet,
    (first) => pace(first, firstRange, range),
    () => {
      if (!flight.value) flight.value = { ...make(), id: ++count }
    },
  )
  return flight
}

// Águia planando de dia nas montanhas.
const eagle = useFlight(
  () => props.landscape === 'mountains' && props.moments.day,
  [20, 80],
  [90, 240],
  () => ({ y: props.height * between(0.18, 0.4), toRight: Math.random() < 0.5, duration: 48 }),
)
// Pássaros em V ao entardecer nas colinas.
const birds = useFlight(
  () => props.landscape === 'hills' && props.moments.dusk,
  [5, 20],
  [40, 90],
  () => ({ y: props.height * between(0.2, 0.42), toRight: Math.random() < 0.5, duration: 38 }),
)
// Gaivotas planando no céu do mar (de dia e ao entardecer).
const seagulls = useFlight(
  () => props.landscape === 'sea' && (props.moments.day || props.moments.dusk || props.moments.dawn),
  [12, 36],
  [45, 110],
  () => ({ y: props.height * between(0.24, 0.48), toRight: Math.random() < 0.5, duration: 42 }),
)
// Bando de pássaros sobre a floresta (dia e amanhecer; mais frequente com tráfego de rede alto).
const forestBirds = ref<Flight | null>(null)
let forestBirdId = 0
useRecurring(
  () => props.landscape === 'forest' && (props.moments.day || props.moments.dawn || props.moments.dusk) && !props.paused && !props.wet,
  (first) => {
    if (props.often) return between(3, 6)
    const factor = 1.35 - Math.min(1, props.traffic ?? 0.25) * 0.75
    return (first ? between(12, 36) : between(45, 110)) * factor
  },
  () => {
    if (!forestBirds.value) {
      forestBirds.value = { id: ++forestBirdId, y: props.height * between(0.32, 0.54), toRight: Math.random() < 0.5, duration: 30 }
    }
  },
)
const FOREST_FLOCK = [
  [0, 0],
  [-15, -7],
  [-24, 6],
  [-36, -4],
  [-48, 8],
]
const GULLS = [
  [0, 0],
  [-22, -10],
  [-36, 7],
  [-56, -4],
]
const V = [
  [0, 0],
  [-16, -9],
  [-16, 9],
  [-32, -18],
  [-32, 18],
  [-48, -27],
  [-48, 27],
]

// Fogos no Réveillon em todos os céus: grandes sobre a cidade, menores e mais baixos (longe) nos outros.
const bursts = ref<Burst[]>([])
let burstCount = 0
useRecurring(
  () => props.newYear && !props.paused,
  (first) => (first ? 1 : between(0.4, 1.6)),
  () => {
    if (bursts.value.length < 8) bursts.value = [...bursts.value, makeBurst(++burstCount, props.width, props.height, Math.random, props.landscape !== 'city')]
  },
)
const doneBurst = (id: number) => (bursts.value = bursts.value.filter((b) => b.id !== id))

let manualFlightId = 20_000
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    if (kind === 'fireworks') {
      const batch = Array.from({ length: 4 }, () => makeBurst(++burstCount, props.width, props.height, Math.random, props.landscape !== 'city'))
      bursts.value = [...bursts.value.slice(-4), ...batch]
    } else if (kind === 'eagle' && props.landscape === 'mountains') {
      eagle.value = { id: ++manualFlightId, y: props.height * between(0.18, 0.4), toRight: Math.random() < 0.5, duration: 36 }
    } else if (kind === 'balloons' && props.landscape === 'hills') {
      launchBalloons()
    } else if (kind === 'vultures' && props.landscape === 'dunes') {
      manualVultures.value = true
      window.setTimeout(() => (manualVultures.value = false), 60_000)
    } else if (kind === 'birds' && props.landscape === 'hills') {
      birds.value = { id: ++manualFlightId, y: props.height * between(0.2, 0.42), toRight: Math.random() < 0.5, duration: 30 }
    } else if (kind === 'seagulls' && props.landscape === 'sea') {
      seagulls.value = { id: ++manualFlightId, y: props.height * between(0.24, 0.48), toRight: Math.random() < 0.5, duration: 32 }
    } else if (kind === 'forestbirds' && props.landscape === 'forest') {
      forestBirds.value = { id: ++manualFlightId, y: props.height * between(0.32, 0.54), toRight: Math.random() < 0.5, duration: 24 }
    }
  },
)

// Balões de ar quente subindo ao amanhecer nas colinas (raro): 2 a 4, um depois do outro.
interface Balloon {
  x: number
  envelope: string
  stripe: string
  size: number
  delay: number
  drift: number
}
const BALLOON_COLORS = [
  ['#e8533f', '#ffd34d'],
  ['#3d7bd9', '#f4f6fa'],
  ['#7cc36b', '#f2a33a'],
  ['#b05cc8', '#ffe08a'],
] as const
const BALLOON_SECONDS = 80
const balloons = ref<{ id: number; list: Balloon[] } | null>(null)
let balloonId = 0
function launchBalloons() {
  const count = 2 + Math.floor(Math.random() * 3)
  const start = Math.floor(Math.random() * BALLOON_COLORS.length)
  balloons.value = {
    id: ++balloonId,
    list: Array.from({ length: count }, (_, i) => {
      const [envelope, stripe] = BALLOON_COLORS[(start + i) % BALLOON_COLORS.length]!
      return {
        x: props.width * between(0.12, 0.85),
        envelope,
        stripe,
        size: between(20, 34),
        delay: i * between(4, 10),
        drift: between(-120, 120),
      }
    }),
  }
}
useRecurring(
  () => props.landscape === 'hills' && props.moments.dawn && !props.paused && !props.wet,
  (first) => (props.often ? 6 : first ? between(20, 120) : between(900, 2400)),
  () => {
    if (!balloons.value) launchBalloons()
  },
)
const balloonDone = (i: number) => {
  if (balloons.value && i === balloons.value.list.length - 1) balloons.value = null
}

// Urubus circulando lá no alto ao meio-dia, nas dunas.
const manualVultures = ref(false)
const VULTURES = [
  { x: 0.32, y: 0.2, radius: 46, duration: 34, delay: 0, size: 26 },
  { x: 0.36, y: 0.24, radius: 70, duration: 46, delay: 9, size: 22 },
  { x: 0.7, y: 0.16, radius: 38, duration: 40, delay: 4, size: 18 },
]
const vultures = computed(() => {
  const noon = props.landscape === 'dunes' && props.moments.day && (props.hour ?? 12) >= 10 && (props.hour ?? 12) <= 15 && !props.wet
  return noon || manualVultures.value ? VULTURES : []
})

// Borboletas de dia no campo (menos no inverno).
const butterflies = computed(() =>
  props.landscape === 'field' && props.moments.day && props.season !== 'winter' && !props.wet
    ? [
        { left: 18, bottom: 120, color: '#ffd23f', duration: 21, delay: 0 },
        { left: 46, bottom: 90, color: '#f6a6c8', duration: 26, delay: 7 },
        { left: 71, bottom: 140, color: '#ffffff', duration: 23, delay: 3 },
        { left: 86, bottom: 100, color: '#ff9f43', duration: 29, delay: 12 },
      ]
    : [],
)

// Folhas caindo no outono, na floresta.
const LEAF_COLORS = ['#d9822b', '#c0472f', '#e6b33a', '#9c5a2e']
const leaves = computed(() =>
  (props.landscape === 'forest' || props.landscape === 'hills') && props.season === 'autumn'
    ? Array.from({ length: props.landscape === 'hills' ? 8 : 14 }, (_, i) => ({
        left: (i * 37 + 11) % 100,
        color: LEAF_COLORS[i % LEAF_COLORS.length]!,
        duration: 11 + (i % 5) * 2.3,
        delay: (i * 1.7) % 14,
        sway: 3 + (i % 3),
      }))
    : [],
)
</script>

<template>
  <div class="life" :class="{ paused }" aria-hidden="true">
    <svg
      v-if="eagle"
      :key="`e${eagle.id}`"
      class="flier"
      :style="{ top: `${eagle.y}px`, '--from': eagle.toRight ? '-60px' : `${width + 60}px`, '--to': eagle.toRight ? `${width + 60}px` : '-60px', animationDuration: often ? '14s' : `${eagle.duration}s` }"
      width="40"
      height="20"
      viewBox="-20 -10 40 20"
      v-finished="() => (eagle = null)"
    >
      <g class="glide" :transform="eagle.toRight ? '' : 'scale(-1 1)'">
        <path d="M-18 -1 Q-9 -6 -2 -1 L0 1 L2 -1 Q9 -6 18 -1 Q9 -3 2 2 L0 4 L-2 2 Q-9 -3 -18 -1 Z" fill="#26283a" :opacity="0.85" />
      </g>
    </svg>

    <svg
      v-if="birds"
      :key="`b${birds.id}`"
      class="flier"
      :style="{ top: `${birds.y}px`, '--from': birds.toRight ? '-80px' : `${width + 80}px`, '--to': birds.toRight ? `${width + 80}px` : '-80px', animationDuration: often ? '12s' : `${birds.duration}s` }"
      width="70"
      height="70"
      viewBox="-60 -35 70 70"
      v-finished="() => (birds = null)"
    >
      <g class="dodge" :class="{ gusted: gust }">
      <g :transform="birds.toRight ? '' : 'translate(-50 0) scale(-1 1)'" fill="none" stroke="#1d1a2e" stroke-width="1.4" stroke-linecap="round">
        <path v-for="(p, i) in V" :key="i" class="flap" :style="{ animationDelay: `-${i * 0.15}s` }" :d="`M${p[0]! - 5} ${p[1]! - 2} Q${p[0]! - 2.5} ${p[1]! - 4} ${p[0]} ${p[1]} Q${p[0]! + 2.5} ${p[1]! - 4} ${p[0]! + 5} ${p[1]! - 2}`" />
      </g>
      </g>
    </svg>

    <svg
      v-if="forestBirds"
      :key="`fb${forestBirds.id}`"
      class="flier forest-birds"
      :style="{ top: `${forestBirds.y}px`, '--from': forestBirds.toRight ? '-80px' : `${width + 80}px`, '--to': forestBirds.toRight ? `${width + 80}px` : '-80px', animationDuration: often ? '10s' : `${forestBirds.duration}s` }"
      width="68"
      height="40"
      viewBox="-56 -20 68 40"
      v-finished="() => (forestBirds = null)"
    >
      <g class="dodge" :class="{ gusted: gust }">
      <g :transform="forestBirds.toRight ? '' : 'translate(-46 0) scale(-1 1)'" fill="none" stroke="#1d2722" stroke-width="1.35" stroke-linecap="round">
        <path v-for="(p, i) in FOREST_FLOCK" :key="i" class="flap" :style="{ animationDelay: `-${i * 0.16}s` }" :d="`M${p[0]! - 4.5} ${p[1]! - 1.8} Q${p[0]! - 2} ${p[1]! - 3.6} ${p[0]} ${p[1]} Q${p[0]! + 2} ${p[1]! - 3.6} ${p[0]! + 4.5} ${p[1]! - 1.8}`" />
      </g>
      </g>
    </svg>

    <div
      v-for="(v, i) in vultures"
      :key="`v${i}`"
      class="vulture-orbit"
      :style="{ left: `${v.x * width}px`, top: `${v.y * height}px`, '--r': `${v.radius}px`, animationDuration: often ? '10s' : `${v.duration}s`, animationDelay: `-${v.delay}s` }"
    >
      <svg class="vulture" :width="v.size" :height="v.size / 2" viewBox="-20 -10 40 20">
        <path d="M-19 0 Q-14 -3 -9 -2 Q-4 -4 -1.5 -1 L0 -2 L1.5 -1 Q4 -4 9 -2 Q14 -3 19 0 L17 1 L15 0.2 L13 1.2 Q6 -0.4 1.5 2 L0 4 L-1.5 2 Q-6 -0.4 -13 1.2 L-15 0.2 L-17 1 Z" fill="#2a2420" :opacity="0.8 - night * 0.4" />
      </svg>
    </div>

    <template v-if="balloons">
      <svg
        v-for="(b, i) in balloons.list"
        :key="`${balloons.id}-${i}`"
        class="balloon"
        :style="{
          left: `${b.x}px`,
          top: `${height - 300}px`,
          '--rise': `${-(height - 300) + height * 0.12}px`,
          '--drift': `${b.drift}px`,
          animationDuration: `${BALLOON_SECONDS}s`,
          animationDelay: `${b.delay}s`,
        }"
        :width="b.size"
        :height="b.size * 1.45"
        viewBox="-10 -12 20 29"
        v-finished="() => balloonDone(i)"
      >
        <g :opacity="1 - night * 0.55">
          <path d="M0 -12 C8 -12 10 -5 9 0 C8 4 4 7 2 9 L-2 9 C-4 7 -8 4 -9 0 C-10 -5 -8 -12 0 -12 Z" :fill="b.envelope" />
          <path d="M0 -12 C3 -12 3.6 -5 3.2 0 C2.8 4 1.4 7 0.8 9 L-0.8 9 C-1.4 7 -2.8 4 -3.2 0 C-3.6 -5 -3 -12 0 -12 Z" :fill="b.stripe" />
          <path d="M-2 9 L-1.6 13 M2 9 L1.6 13" stroke="#5a4636" stroke-width="0.4" />
          <rect x="-1.8" y="13" width="3.6" height="2.8" rx="0.4" fill="#8a6440" />
        </g>
      </svg>
    </template>

    <svg
      v-if="seagulls"
      :key="`g${seagulls.id}`"
      class="flier sea-gulls"
      :style="{
        top: `${seagulls.y}px`,
        '--from': seagulls.toRight ? '-90px' : `${width + 90}px`,
        '--to': seagulls.toRight ? `${width + 90}px` : '-90px',
        animationDuration: often ? '14s' : `${seagulls.duration}s`,
      }"
      width="80"
      height="46"
      viewBox="-66 -22 80 46"
      v-finished="() => (seagulls = null)"
    >
      <g :transform="seagulls.toRight ? '' : 'translate(-54 0) scale(-1 1)'" fill="none" stroke="#f2f6ff" stroke-width="1.5" stroke-linecap="round" :opacity="0.88 - night * 0.45">
        <path
          v-for="(p, i) in GULLS"
          :key="i"
          class="flap"
          :style="{ animationDelay: `-${i * 0.24}s` }"
          :d="`M${p[0]! - 7} ${p[1]! - 1} Q${p[0]! - 3.5} ${p[1]! - 5.5} ${p[0]} ${p[1]} Q${p[0]! + 3.5} ${p[1]! - 5.5} ${p[0]! + 7} ${p[1]! - 1}`"
        />
      </g>
    </svg>

    <div v-for="b in bursts" :key="b.id" class="burst" :style="{ left: `${b.x}px`, top: `${b.y}px`, '--r': `${b.radius}px`, '--c': b.color }">
      <i v-for="(a, k) in b.sparks" :key="k" :style="{ '--a': `${a}deg` }" v-finished="() => k === 0 && doneBurst(b.id)" />
    </div>

    <span
      v-for="(f, i) in butterflies"
      :key="`f${i}`"
      class="butterfly"
      :style="{ left: `${f.left}%`, bottom: `${f.bottom}px`, '--c': f.color, animationDuration: `${f.duration}s`, animationDelay: `-${f.delay}s` }"
    >
      <i /><i />
    </span>

    <span
      v-for="(l, i) in leaves"
      :key="`l${i}`"
      class="leaf"
      :style="{ left: `${l.left}%`, background: l.color, animationDuration: `${l.duration}s, ${l.sway}s`, animationDelay: `-${l.delay}s, -${l.delay}s` }"
    />

    <SkyUfo :active="night >= 0.9 && !wet && !calm" :paused="paused" :width="width" :height="height" :often="often" :rare-event="rareEvent" />
    <SkyBats
      :active="(festive?.halloween ?? false) && night >= 0.6 && !calm"
      :paused="paused"
      :width="width"
      :height="height"
      :moon="moon ?? null"
      :rare-event="rareEvent"
    />
    <SkySanta :active="night >= 0.6 && !calm" :paused="paused" :width="width" :height="height" :festive="festive ?? NO_FESTIVE" :now="now ?? new Date()" :moon="moon ?? null" :rare-event="rareEvent" />
  </div>
</template>

<style scoped>
.life {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}
.balloon {
  position: absolute;
  opacity: 0;
  animation-name: balloon-rise;
  animation-timing-function: ease-out;
  animation-fill-mode: both;
}
@keyframes balloon-rise {
  0% {
    transform: translate(0, 0);
    opacity: 0;
  }
  8% {
    opacity: 1;
  }
  92% {
    opacity: 1;
  }
  100% {
    transform: translate(var(--drift), var(--rise));
    opacity: 0;
  }
}
/* Rajada: o bando sobe e se abre um pouco contra o vento, e volta devagar. */
.dodge {
  transform-box: fill-box;
  transform-origin: center;
  transition: transform 1.6s ease-in-out;
}
.dodge.gusted {
  transform: translate(6px, -9px) rotate(-9deg) scale(1.08, 0.92);
}
.flier {
  position: absolute;
  left: 0;
  overflow: visible;
  animation: cross linear forwards;
}
@keyframes cross {
  from {
    transform: translateX(var(--from));
  }
  to {
    transform: translateX(var(--to));
  }
}
.glide {
  animation: glide 9s ease-in-out infinite alternate;
}
@keyframes glide {
  from {
    transform: translateY(-6px) rotate(-4deg);
  }
  to {
    transform: translateY(10px) rotate(5deg);
  }
}
.flap {
  transform-box: fill-box;
  transform-origin: center;
  animation: flap 0.9s ease-in-out infinite alternate;
}
@keyframes flap {
  to {
    transform: scaleY(-0.6);
  }
}
.burst {
  position: absolute;
  width: 0;
  height: 0;
}
.burst i {
  position: absolute;
  left: 0;
  top: -1px;
  width: 9px;
  height: 2.5px;
  border-radius: 2px;
  background: linear-gradient(90deg, transparent, var(--c));
  box-shadow: 0 0 8px 1px var(--c);
  transform-origin: 0 50%;
  animation: spark 1.8s cubic-bezier(0.1, 0.7, 0.3, 1) forwards;
}
@keyframes spark {
  0% {
    transform: rotate(var(--a)) translateX(0);
    opacity: 1;
  }
  70% {
    opacity: 0.9;
  }
  100% {
    transform: rotate(var(--a)) translateX(var(--r)) translateY(18px);
    opacity: 0;
  }
}
.butterfly {
  position: absolute;
  width: 10px;
  height: 8px;
  animation: flutter ease-in-out infinite alternate;
}
.butterfly i {
  position: absolute;
  top: 0;
  width: 5px;
  height: 7px;
  border-radius: 60% 40% 50% 50%;
  background: var(--c);
  opacity: 0.9;
  animation: wing 0.25s ease-in-out infinite alternate;
}
.butterfly i:first-child {
  left: 0;
  transform-origin: right center;
}
.butterfly i:last-child {
  right: 0;
  transform-origin: left center;
}
@keyframes wing {
  to {
    transform: scaleX(0.2);
  }
}
@keyframes flutter {
  0% {
    transform: translate(0, 0);
  }
  25% {
    transform: translate(60px, -40px);
  }
  50% {
    transform: translate(130px, 10px);
  }
  75% {
    transform: translate(70px, 50px);
  }
  100% {
    transform: translate(-30px, 20px);
  }
}
.leaf {
  position: absolute;
  top: -20px;
  width: 7px;
  height: 4px;
  border-radius: 70% 10%;
  animation-name: fall, tumble;
  animation-timing-function: linear, ease-in-out;
  animation-iteration-count: infinite, infinite;
  animation-direction: normal, alternate;
}
@keyframes fall {
  from {
    translate: 0 0;
  }
  to {
    translate: 80px 110vh;
  }
}
@keyframes tumble {
  from {
    transform: translateX(-18px) rotate(-40deg);
  }
  to {
    transform: translateX(18px) rotate(220deg);
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .butterfly,
  .butterfly i,
  .leaf,
  .glide,
  .flap {
    animation: none;
  }
  .leaf {
    display: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .butterfly,
:root.deskweb-reduce-motion .butterfly i,
:root.deskweb-reduce-motion .leaf,
:root.deskweb-reduce-motion .glide,
:root.deskweb-reduce-motion .flap {
  animation: none;
}
:root.deskweb-reduce-motion .leaf {
  display: none;
}
.vulture-orbit {
  position: absolute;
  width: 0;
  height: 0;
  animation: orbit linear infinite;
}
.vulture {
  position: absolute;
  left: var(--r);
  top: 0;
  transform: translate(-50%, -50%) rotate(90deg);
  animation: tilt 5s ease-in-out infinite;
}
@keyframes orbit {
  to {
    transform: rotate(360deg);
  }
}
@keyframes tilt {
  50% {
    transform: translate(-50%, -50%) rotate(90deg) scaleX(0.82);
  }
}
</style>
