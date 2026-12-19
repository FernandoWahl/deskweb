<script setup lang="ts">
// Ovos de Páscoa pintados, escondidos na grama em (x, y), no chão. Três ovos de cores variadas pela semente.
import { computed } from 'vue'

const props = withDefaults(defineProps<{ x: number; y: number; s?: number; night: number; seed?: number }>(), { s: 1, seed: 0 })

const COLORS = ['#f27fa8', '#7cc6f2', '#f5d34c', '#9be07a', '#c69cf2', '#ff9f5a'] as const
const SPOTS = [
  { x: -1.3, r: -14 },
  { x: 0, r: 6 },
  { x: 1.35, r: 18 },
] as const

const eggs = computed(() =>
  SPOTS.map((spot, i) => ({
    ...spot,
    color: COLORS[(i * 2 + props.seed) % COLORS.length]!,
    stripe: COLORS[(i * 2 + props.seed + 3) % COLORS.length]!,
  })),
)
</script>

<template>
  <g :transform="`translate(${x} ${y}) scale(${s})`" :opacity="1 - night * 0.55">
    <g v-for="(egg, i) in eggs" :key="i" :transform="`translate(${egg.x} 0) rotate(${egg.r} 0 -0.75)`">
      <ellipse cx="0" cy="-0.75" rx="0.55" ry="0.75" :fill="egg.color" />
      <path d="M-0.53 -0.85 Q-0.27 -0.6 0 -0.85 Q0.27 -1.1 0.53 -0.85" fill="none" :stroke="egg.stripe" stroke-width="0.16" />
      <ellipse cx="-0.18" cy="-1.05" rx="0.12" ry="0.2" fill="#fff" opacity="0.45" />
    </g>
    <path d="M-2.1 0 Q-1.8 -0.6 -1.5 0 M-0.6 0 Q-0.4 -0.7 -0.2 0 M0.6 0 Q0.85 -0.65 1.1 0 M1.9 0 Q2.1 -0.5 2.3 0" fill="none" stroke="#4f8a3a" stroke-width="0.18" />
  </g>
</template>
