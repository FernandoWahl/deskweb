<script setup lang="ts">
// Vida no céu, por cima da paisagem: águia (montanhas), pássaros em V ao entardecer (colinas),
// fogos no Réveillon (cidade), borboletas de dia (campo) e folhas caindo no outono (floresta).
import { computed, ref } from 'vue'
import type { Landscape } from './landscapes'
import { makeBurst, type Burst, type Moments, type Season } from './life'
import { useRecurring } from './recurring'

const props = defineProps<{
  landscape: Landscape
  moments: Moments
  night: number
  season: Season
  newYear: boolean
  /** Chovendo ou nevando: bichos ficam quietos. */
  wet: boolean
  width: number
  height: number
  paused: boolean
  often?: boolean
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
const V = [
  [0, 0],
  [-16, -9],
  [-16, 9],
  [-32, -18],
  [-32, 18],
  [-48, -27],
  [-48, 27],
]

// Fogos no Réveillon, na cidade.
const bursts = ref<Burst[]>([])
let burstCount = 0
useRecurring(
  () => props.landscape === 'city' && props.newYear && !props.paused,
  (first) => (first ? 1 : between(0.4, 1.6)),
  () => {
    if (bursts.value.length < 8) bursts.value = [...bursts.value, makeBurst(++burstCount, props.width, props.height)]
  },
)
const doneBurst = (id: number) => (bursts.value = bursts.value.filter((b) => b.id !== id))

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
  props.landscape === 'forest' && props.season === 'autumn'
    ? Array.from({ length: 14 }, (_, i) => ({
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
      @animationend.self="eagle = null"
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
      @animationend.self="birds = null"
    >
      <g :transform="birds.toRight ? '' : 'translate(-50 0) scale(-1 1)'" fill="none" stroke="#1d1a2e" stroke-width="1.4" stroke-linecap="round">
        <path v-for="(p, i) in V" :key="i" class="flap" :style="{ animationDelay: `-${i * 0.15}s` }" :d="`M${p[0]! - 5} ${p[1]! - 2} Q${p[0]! - 2.5} ${p[1]! - 4} ${p[0]} ${p[1]} Q${p[0]! + 2.5} ${p[1]! - 4} ${p[0]! + 5} ${p[1]! - 2}`" />
      </g>
    </svg>

    <div v-for="b in bursts" :key="b.id" class="burst" :style="{ left: `${b.x}px`, top: `${b.y}px`, '--r': `${b.radius}px`, '--c': b.color }">
      <i v-for="(a, k) in b.sparks" :key="k" :style="{ '--a': `${a}deg` }" @animationend="k === 0 && doneBurst(b.id)" />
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
  </div>
</template>

<style scoped>
.life {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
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
</style>
