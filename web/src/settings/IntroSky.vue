<script setup lang="ts">
// O painel da esquerda: a mesma colina com a casa, do amanhecer (primeiro passo) à noite (último).
import { computed } from 'vue'

const props = defineProps<{ step: number }>()

interface Look {
  sky: string[]
  sun: string
  x: number
  y: number
  r: number
  back: string
  front: string
  stars?: boolean
  moon?: boolean
}
const [W, H] = [320, 600]
const LOOKS: Look[] = [
  { sky: ['#262A66', '#7A3D78', '#E0705A', '#FFD27A'], sun: '#FFE3A3', x: 0.62, y: 0.71, r: 46, back: '#4A2A52', front: '#2A1830', stars: true },
  { sky: ['#3B78C9', '#8EC1EE', '#D6ECFA'], sun: '#FFF1C4', x: 0.74, y: 0.2, r: 34, back: '#6FAE5F', front: '#4E8C46' },
  { sky: ['#4A74B8', '#A9BFDC', '#F7DDA8'], sun: '#FFE9B0', x: 0.6, y: 0.45, r: 36, back: '#7E9A55', front: '#55753F' },
  { sky: ['#3A3E7A', '#C9636A', '#F6B35E', '#FFD27A'], sun: '#FFE7AE', x: 0.34, y: 0.76, r: 40, back: '#5A2F55', front: '#2A1830' },
  { sky: ['#0B0C10', '#1B1E44', '#262A66'], sun: '#EDEBDF', x: 0.74, y: 0.21, r: 26, back: '#15173A', front: '#0E0F22', stars: true, moon: true },
]
const STARS = [
  [0.12, 0.1, 2.6], [0.3, 0.21, 2], [0.47, 0.08, 3], [0.22, 0.37, 2.2], [0.56, 0.32, 2.4],
  [0.9, 0.39, 2], [0.38, 0.51, 2.6], [0.81, 0.53, 2.2], [0.09, 0.58, 2], [0.63, 0.44, 1.8],
] as const

const look = computed(() => LOOKS[props.step]!)
const house = computed(() => {
  const day = props.step === 1 || props.step === 2
  return day ? { roof: '#B5543E', wall: '#F2E6D0', window: '#3B78C9' } : { roof: look.value.front, wall: look.value.front, window: '#FFD27A' }
})
const hill = (top: number, mid: number, end: number) => {
  const at = (x: number, y: number) => `${x * W},${y * H}`
  return `M${at(0, top)}C${at(0.19, mid)} ${at(0.38, mid + 0.02)} ${at(0.56, top + 0.005)}C${at(0.75, top + 0.03)} ${at(0.88, top + 0.04)} ${at(1, end)}V${H}H0Z`
}
const [BACK, FRONT] = [hill(0.745, 0.69, 0.727), hill(0.833, 0.78, 0.85)]
</script>

<template>
  <svg class="sky" :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
    <defs>
      <linearGradient id="intro-sky" x1="0" y1="0" x2="0" y2="1">
        <stop v-for="(color, i) in look.sky" :key="i" :offset="i / (look.sky.length - 1)" :stop-color="color" />
      </linearGradient>
    </defs>
    <rect :width="W" :height="H" fill="url(#intro-sky)" />
    <g v-if="look.stars" fill="#fff" opacity="0.75">
      <circle v-for="([x, y, size], i) in STARS" :key="i" :cx="x * W" :cy="y * H" :r="size / 2" />
    </g>
    <circle class="sun" :r="look.r" :fill="look.sun" :style="{ transform: `translate(${look.x * W}px, ${look.y * H}px)` }" />
    <circle v-if="look.moon" :cx="look.x * W + 12" :cy="look.y * H - 8" :r="look.r * 0.925" :fill="look.sky[1]" />
    <path :d="BACK" :fill="look.back" />
    <path :d="FRONT" :fill="look.front" />
    <g :transform="`translate(${0.26 * W - 17} ${0.79 * H - 15})`">
      <path d="M17 0 34 13H0Z" :fill="house.roof" />
      <rect x="4" y="13" width="26" height="17" :fill="house.wall" />
      <rect x="11" y="17.5" width="6" height="6" :fill="house.window" />
    </g>
  </svg>
</template>

<style scoped>
.sky { display: block; width: 100%; height: 100%; }
.sun, path, rect { transition: transform 0.6s ease-in-out, fill 0.6s ease-in-out; }
@media (prefers-reduced-motion: reduce) { .sun, path, rect { transition: none; } }
</style>
