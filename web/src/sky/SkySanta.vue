<script setup lang="ts">
// Papai Noel: trenó colorido com 4 renas cruzando o céu à noite na temporada de Natal. Na noite de 24, perto da
// meia-noite, passa com certeza, e de preferência pela frente da lua. O menu de debug chama na hora.
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import { SANTA_CHECK_SECONDS, shouldSpawnSanta, type Festive } from './holidays'
import { useRecurring } from './recurring'

const props = defineProps<{
  active: boolean
  paused: boolean
  width: number
  height: number
  festive: Festive
  /** Hora da cena (a do relógio simulado no Debug). */
  now: Date
  /** Lua no céu (px), se estiver à vista: o trenó passa pela frente dela. */
  moon: { x: number; y: number } | null
  rareEvent?: RareEventTrigger | null
}>()

const DURATION = 16

interface Flight {
  id: number
  toRight: boolean
  /** Altura na entrada, no meio e na saída (px): um arco suave. */
  y0: number
  y1: number
  y2: number
}
const flight = ref<Flight | null>(null)
let count = 0
/** Ano em que já passou à meia-noite de Natal (uma vez por noite de 24). */
let flewAtMidnight: number | null = null

function spawn() {
  const h = props.height
  const toRight = Math.random() < 0.5
  // Pela frente da lua quando ela está no alto; senão, no terço de cima do céu.
  const mid = props.moon && props.moon.y > 30 && props.moon.y < h * 0.6 ? props.moon.y : h * (0.16 + Math.random() * 0.14)
  flight.value = { id: ++count, toRight, y0: mid + h * 0.08, y1: mid, y2: mid - h * 0.1 }
}

useRecurring(
  () => props.active && !props.paused && props.festive.christmas,
  (first) => (first ? 20 : SANTA_CHECK_SECONDS),
  () => {
    if (flight.value) return
    const year = props.now.getFullYear()
    if (shouldSpawnSanta(props.festive, props.now, flewAtMidnight === year)) {
      if (props.festive.christmasEve) flewAtMidnight = year
      spawn()
    }
  },
)

watch(
  () => props.rareEvent?.seq,
  () => {
    if (props.rareEvent?.kind === 'santa') spawn()
  },
)

/** Atravessa a tela passando pelo x da lua (ou pelo meio) na metade do voo. */
const style = computed(() => {
  const f = flight.value
  if (!f) return {}
  const w = props.width
  const midX = props.moon ? props.moon.x : w / 2
  const start = f.toRight ? -160 : w + 160
  const end = f.toRight ? w + 160 : -160
  return {
    '--x0': `${start}px`,
    '--x1': `${midX}px`,
    '--x2': `${end}px`,
    '--y0': `${f.y0}px`,
    '--y1': `${f.y1}px`,
    '--y2': `${f.y2}px`,
    '--flip': f.toRight ? '1' : '-1',
    animationDuration: `${DURATION}s`,
  }
})
</script>

<template>
  <div class="santas" :class="{ paused }" aria-hidden="true">
    <span v-if="flight" :key="flight.id" class="santa" :style="style" v-finished="() => (flight = null)">
      <svg width="94" height="26" viewBox="0 0 206 56">
        <!-- Rédeas: da mão do Papai Noel às coleiras -->
        <path d="M57 25 Q74 31 92 27 T120 24 T148 27 T190 25" stroke="#d9a441" stroke-width="0.8" fill="none" />

        <!-- Saco de presentes -->
        <g>
          <rect x="11" y="3.5" width="8" height="8" rx="0.8" fill="#2f9e5b" transform="rotate(-10 15 7)" />
          <path d="M15 3.4 v8 M11 7.4 h8" stroke="#ffe08a" stroke-width="1.1" transform="rotate(-10 15 7)" />
          <rect x="20" y="2.5" width="8.5" height="8" rx="0.8" fill="#3f7fd0" transform="rotate(9 24 6)" />
          <path d="M24.2 2.5 v8 M20 6.5 h8.5" stroke="#ffffff" stroke-width="1.1" transform="rotate(9 24 6)" />
          <path d="M11 32 Q3 15 13 10 Q21 7.5 29 10 Q36 15 31 32 Z" fill="#9a683d" />
          <path d="M14 14 Q10 21 14 30 M25 12 Q29 21 26 31" stroke="#7a4f2c" stroke-width="1" fill="none" stroke-linecap="round" />
          <path d="M12.4 10.6 Q21 13.4 29.6 10.6" stroke="#ffe08a" stroke-width="1.4" fill="none" stroke-linecap="round" />
        </g>

        <!-- Papai Noel -->
        <g>
          <path d="M34 35 Q32.5 19 42 18 Q51.5 19 51 35 Z" fill="#d8232f" />
          <path d="M47.6 20.6 Q50.4 26 49.8 34" stroke="#fff7ee" stroke-width="2" fill="none" />
          <path d="M34 28.6 H50.8" stroke="#26202a" stroke-width="2.4" />
          <rect x="45.4" y="27" width="3.2" height="3.2" rx="0.6" fill="none" stroke="#ffd257" stroke-width="1" />
          <path d="M41 22.6 Q46 28.4 53.4 25.4" stroke="#b81a26" stroke-width="4.6" fill="none" stroke-linecap="round" />
          <circle cx="54" cy="25.2" r="2.5" fill="#fff7ee" />
          <circle cx="56.8" cy="24.8" r="2.1" fill="#2f7d4a" />
          <circle cx="44" cy="13" r="5.2" fill="#f4c6a4" />
          <path d="M39.4 12.6 Q38.6 22.6 46.2 22.8 Q52 21 49.8 14.8 Q46.6 16.8 43.6 13.6 Q41.4 14.4 39.4 12.6 Z" fill="#fffaf3" />
          <circle cx="49.2" cy="13" r="1.2" fill="#ea8f74" />
          <circle cx="46.8" cy="11.9" r="0.65" fill="#26202a" />
          <path d="M39 9.6 Q39.4 1.8 46 2.2 Q49.8 4.2 49.8 9.6 Z" fill="#d8232f" />
          <path d="M43.6 2.6 Q35 0.6 34 8" stroke="#d8232f" stroke-width="3" fill="none" stroke-linecap="round" />
          <circle cx="34" cy="9.4" r="2.1" fill="#fffaf3" />
          <rect x="37.8" y="8.2" width="12.8" height="3" rx="1.5" fill="#fffaf3" />
        </g>

        <!-- Trenó -->
        <g fill="none" stroke-linecap="round">
          <path d="M20 41 V48 M48 41 V48" stroke="#c98f2b" stroke-width="1.6" />
          <path d="M6 48.4 H58 Q70 48.4 71 40 Q70.8 35.6 67.2 36.8" stroke="#f2bd4a" stroke-width="2.2" />
          <path d="M8 23 Q6 41 18 41.6 H52 Q63 41.4 65 28 Q64.8 23.2 61 23 Q57.6 23.4 57.4 27 Q56 33 48 33 H30 Q20 32.6 18 23 Q13.6 18 8 23 Z" fill="#b3202b" />
          <path d="M10 33 Q12.4 39.6 19 39.6 H51 Q59.4 39.4 62.4 31" stroke="#8c1620" stroke-width="1.4" />
          <path d="M8 23 Q13.6 18 18 23 Q20 32.6 30 33 H48 Q56 33 57.4 27 Q57.6 23.4 61 23" stroke="#ffd257" stroke-width="1.5" />
          <path d="M27 37 q3 -3 6 0 t6 0 t6 0" stroke="#ffd257" stroke-width="1.1" />
        </g>

        <!-- Renas: a da frente é a do nariz vermelho -->
        <g v-for="i in 4" :key="i" :transform="`translate(${80 + (i - 1) * 28} ${i % 2 ? 15 : 18})`">
          <g class="deer" fill="none" stroke-linecap="round" stroke-linejoin="round">
            <g class="leg far"><path d="M8 15 l-1 5 l-3 3.6" stroke="#7b4c2a" stroke-width="1.6" /></g>
            <g class="leg near"><path d="M16 15 l1 5 l3.4 3" stroke="#7b4c2a" stroke-width="1.6" /></g>
            <path d="M3.6 11.4 l-3 -1.6 l0.8 3.2 Z" fill="#f6e6cc" />
            <path d="M3 13 Q3 9 8 9 L16.6 9 Q20 8 21.4 4.4 L24.6 3.4 L25 6.4 Q23.4 12.4 20 15 Q18 17 13 16.6 L7 17 Q3 17 3 13 Z" fill="#b5794a" />
            <path d="M6 16.4 Q12 18 18 15.8 Q12 14.6 6 16.4 Z" fill="#ecd0a6" />
            <g class="leg near"><path d="M6 15.4 l-2.6 4.6 l1.6 4.4" stroke="#a16a3e" stroke-width="1.8" /></g>
            <g class="leg far"><path d="M17.6 15 l3.6 4 l-0.8 4.6" stroke="#a16a3e" stroke-width="1.8" /></g>
            <path d="M23.2 1.8 q-0.8 -3.4 -3.4 -5 M22.6 -0.8 l-3 0.2 M24.8 1.4 q0.8 -3.2 3.2 -4.6 M25.5 -0.8 l2.6 0.3" stroke="#f0d6a4" stroke-width="1" />
            <path d="M22.8 2.8 l-3 -0.8 l2.4 2.4 Z" fill="#8f5c35" />
            <ellipse cx="25.6" cy="3.8" rx="3.6" ry="2.3" transform="rotate(14 25.6 3.8)" fill="#b5794a" />
            <ellipse cx="28" cy="4.8" rx="1.7" ry="1.4" fill="#ecd0a6" />
            <circle cx="25.4" cy="3.1" r="0.55" fill="#26202a" />
            <path d="M19.4 7.6 L23.6 10" stroke="#d8232f" stroke-width="1.7" />
            <circle cx="22.4" cy="11.4" r="1.1" fill="#ffd257" />
            <g v-if="i === 4" class="nose">
              <circle cx="29.3" cy="4.6" r="3.2" fill="#ff4a4a" opacity="0.35" />
              <circle cx="29.3" cy="4.6" r="1.4" fill="#ff3b3b" />
            </g>
            <circle v-else cx="29.2" cy="4.5" r="0.8" fill="#3a2418" />
          </g>
        </g>
      </svg>
    </span>
  </div>
</template>

<style scoped>
.santas {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}
.santa {
  position: absolute;
  left: -47px;
  top: -13px;
  animation-name: santa-fly;
  animation-timing-function: linear;
  animation-fill-mode: forwards;
  filter: drop-shadow(0 0 3px rgba(255, 240, 200, 0.35));
}
.santa svg {
  transform: scaleX(var(--flip));
}
.deer {
  animation: gallop 0.5s ease-in-out infinite alternate;
}
:nth-child(even) > .deer {
  animation-delay: -0.25s;
}
.leg {
  transform-box: fill-box;
  transform-origin: 50% 0;
  animation: leg-back 0.5s ease-in-out infinite alternate;
}
.leg.near {
  animation-name: leg-front;
}
.nose {
  animation: nose 1s steps(1) infinite;
}
.paused .santa,
.paused .deer,
.paused .leg,
.paused .nose {
  animation-play-state: paused;
}
@keyframes santa-fly {
  0% {
    transform: translate(var(--x0), var(--y0));
  }
  50% {
    transform: translate(var(--x1), var(--y1));
  }
  100% {
    transform: translate(var(--x2), var(--y2));
  }
}
@keyframes gallop {
  to {
    transform: translateY(-1.4px);
  }
}
@keyframes leg-back {
  from {
    transform: rotate(-16deg);
  }
  to {
    transform: rotate(18deg);
  }
}
@keyframes leg-front {
  from {
    transform: rotate(18deg);
  }
  to {
    transform: rotate(-16deg);
  }
}
@keyframes nose {
  50% {
    opacity: 0.4;
  }
}
@media (prefers-reduced-motion: reduce) {
  .deer,
  .leg,
  .nose {
    animation: none;
  }
}
:root.deskweb-reduce-motion .deer,
:root.deskweb-reduce-motion .leg,
:root.deskweb-reduce-motion .nose {
  animation: none;
}
</style>
