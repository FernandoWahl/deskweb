<script setup lang="ts">
// Papai Noel: trenó com 4 renas em silhueta cruzando o céu à noite na temporada de Natal. Na noite de 24, perto da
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
      <svg width="132" height="34" viewBox="0 0 132 34">
        <g fill="#1d1b2b">
          <!-- Renas: corpo, pernas em galope, chifres -->
          <g v-for="i in 4" :key="i" :transform="`translate(${70 + (i - 1) * 15} ${i % 2 ? 9 : 11})`">
            <g class="deer">
              <ellipse cx="6" cy="6" rx="6" ry="2.6" />
              <path d="M11 5 L14 1.5 L15.2 2.4 L13 6 Z" />
              <path d="M14 1.6 l1.2 -2.2 M14.6 1.4 l2.2 -1.2 M13.8 2 l-0.6 -2.4" stroke="#1d1b2b" stroke-width="0.7" />
              <path d="M2 7.5 l-2.4 3 M4 8 l-0.6 3.4 M8 8 l1.6 3 M10 7.4 l2.6 2.2" stroke="#1d1b2b" stroke-width="1" stroke-linecap="round" />
            </g>
          </g>
          <!-- Arreios -->
          <path d="M44 20 Q60 14 74 15 M74 15 L119 13" stroke="#1d1b2b" stroke-width="0.6" fill="none" />
          <!-- Trenó com o saco de presentes e o Papai Noel -->
          <path d="M8 19 h34 q6 0 6 -6 v-2 h-4 v3 q0 3 -3 3 h-31 Z" />
          <path d="M6 25 h38 q5 0 7 -4" stroke="#1d1b2b" stroke-width="1.6" fill="none" stroke-linecap="round" />
          <path d="M14 19 v6 M36 19 v6" stroke="#1d1b2b" stroke-width="1.2" />
          <circle cx="16" cy="9" r="6.5" />
          <circle cx="32" cy="9" r="3.2" />
          <path d="M30 6 l4 -5 l2.6 2.6 z" />
        </g>
        <!-- Nariz vermelho da rena da frente -->
        <circle class="nose" cx="129.4" cy="12.6" r="1.5" fill="#ff3b3b" />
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
  left: -66px;
  top: -17px;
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
.nose {
  animation: nose 1s steps(1) infinite;
  filter: drop-shadow(0 0 3px #ff3b3b);
}
.paused .santa,
.paused .deer,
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
@keyframes nose {
  50% {
    opacity: 0.4;
  }
}
@media (prefers-reduced-motion: reduce) {
  .deer,
  .nose {
    animation: none;
  }
}
:root.deskweb-reduce-motion .deer,
:root.deskweb-reduce-motion .nose {
  animation: none;
}
</style>
