<script setup lang="ts">
// Morcegos no Halloween: de vez em quando um bando pequeno cruza o céu à noite, passando perto da lua
// quando ela está à vista. O Debug da Cena chama um bando na hora (evento "Morcegos").
import { ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { useRecurring } from './recurring'

const props = defineProps<{
  active: boolean
  paused: boolean
  width: number
  height: number
  moon: { x: number; y: number } | null
  rareEvent?: RareEventTrigger | null
}>()

const DURATION = 11

interface Bat {
  dy: number
  delay: number
  size: number
  flap: number
}
interface Flock {
  id: number
  y: number
  toRight: boolean
  bats: Bat[]
}

const flock = ref<Flock | null>(null)
let count = 0

function spawn() {
  const n = 3 + Math.floor(Math.random() * 3)
  const y = props.moon ? props.moon.y + (Math.random() - 0.5) * 60 : props.height * (0.12 + Math.random() * 0.25)
  flock.value = {
    id: ++count,
    y: Math.max(30, Math.min(props.height * 0.5, y)),
    toRight: Math.random() < 0.5,
    bats: Array.from({ length: n }, (_, i) => ({
      dy: (Math.random() - 0.5) * 50,
      delay: i * 0.45 + Math.random() * 0.4,
      size: 14 + Math.random() * 8,
      flap: 0.22 + Math.random() * 0.1,
    })),
  }
  window.setTimeout(() => {
    if (flock.value?.id === count) flock.value = null
  }, (DURATION + 3) * 1000)
}

// Um bando a cada 40 s a 1,5 min de noite fechada no Halloween; o primeiro logo.
useRecurring(
  () => props.active && !props.paused,
  (first) => (first ? 6 + Math.random() * 10 : 40 + Math.random() * 50),
  spawn,
)

watch(
  () => props.rareEvent?.seq,
  () => {
    if (props.rareEvent?.kind === 'bats') spawn()
  },
)
</script>

<template>
  <div v-if="flock" :key="flock.id" class="flock" :class="{ paused }" :style="{ top: `${flock.y}px`, '--w': `${width}px` }" aria-hidden="true">
    <div
      v-for="(b, i) in flock.bats"
      :key="i"
      class="bat"
      :class="flock.toRight ? 'to-right' : 'to-left'"
      :style="{ top: `${b.dy}px`, animationDelay: `${b.delay}s`, animationDuration: `${DURATION}s` }"
    >
      <svg :width="b.size" :height="b.size * 0.55" viewBox="-10 -5 20 11" :style="{ transform: flock.toRight ? undefined : 'scaleX(-1)' }">
        <g class="wings" :style="{ animationDuration: `${b.flap}s` }">
          <path d="M0 0 Q-3 -4 -9 -3 Q-7 -1 -7.5 1 Q-5 0 -4 2 Q-2 0.5 0 1.5 Q2 0.5 4 2 Q5 0 7.5 1 Q7 -1 9 -3 Q3 -4 0 0 Z" fill="#14101c" />
        </g>
        <ellipse cx="0" cy="0.6" rx="1.3" ry="1.8" fill="#14101c" />
        <path d="M-0.9 -0.9 L-0.6 -2.2 L-0.2 -1.1 M0.9 -0.9 L0.6 -2.2 L0.2 -1.1" fill="#14101c" />
      </svg>
    </div>
  </div>
</template>

<style scoped>
.flock {
  position: absolute;
  left: 0;
  right: 0;
  height: 0;
  pointer-events: none;
}
.bat {
  position: absolute;
  left: 0;
  opacity: 0;
  animation-timing-function: linear;
  animation-fill-mode: both;
}
.bat.to-right {
  animation-name: fly-right;
}
.bat.to-left {
  animation-name: fly-left;
}
.wings {
  transform-box: fill-box;
  transform-origin: 50% 40%;
  animation: flap 0.25s ease-in-out infinite alternate;
}
.paused .bat,
.paused .wings {
  animation-play-state: paused;
}
@keyframes flap {
  from {
    transform: scaleY(1);
  }
  to {
    transform: scaleY(-0.55);
  }
}
@keyframes fly-right {
  0% {
    transform: translate(-40px, 0);
    opacity: 1;
  }
  25% {
    transform: translate(calc(var(--w) * 0.25), -18px);
  }
  50% {
    transform: translate(calc(var(--w) * 0.5), 6px);
  }
  75% {
    transform: translate(calc(var(--w) * 0.75), -14px);
  }
  100% {
    transform: translate(calc(var(--w) + 40px), 0);
    opacity: 1;
  }
}
@keyframes fly-left {
  0% {
    transform: translate(calc(var(--w) + 40px), 0);
    opacity: 1;
  }
  25% {
    transform: translate(calc(var(--w) * 0.75), -16px);
  }
  50% {
    transform: translate(calc(var(--w) * 0.5), 8px);
  }
  75% {
    transform: translate(calc(var(--w) * 0.25), -12px);
  }
  100% {
    transform: translate(-40px, 0);
    opacity: 1;
  }
}
</style>
