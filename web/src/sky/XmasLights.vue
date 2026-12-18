<script setup lang="ts">
// Fio de luzinhas de Natal entre dois pontos, com a barriga do fio (`sag`) e lâmpadas piscando em 3 tempos.
// De dia as lâmpadas aparecem apagadas (só a cor); à noite acendem com brilho. Coordenadas de quem usa.
import { computed } from 'vue'
import { XMAS_BULBS } from './holidays'

const props = withDefaults(
  defineProps<{
    night: number
    x1: number
    y1: number
    x2: number
    y2: number
    /** Quanto o fio desce no meio. */
    sag?: number
    /** Lâmpadas no fio. */
    count?: number
    /** Raio da lâmpada. */
    r?: number
    /** Primeira cor (para fios vizinhos não começarem iguais). */
    seed?: number
  }>(),
  { sag: 2, count: 8, r: 0.9, seed: 0 },
)

const bulbs = computed(() => {
  const { x1, y1, x2, y2, sag, count } = props
  const cx = (x1 + x2) / 2
  const cy = (y1 + y2) / 2 + sag * 2
  return Array.from({ length: count }, (_, i) => {
    const t = (i + 0.5) / count
    const u = 1 - t
    return {
      x: u * u * x1 + 2 * u * t * cx + t * t * x2,
      y: u * u * y1 + 2 * u * t * cy + t * t * y2,
      color: XMAS_BULBS[(i + props.seed) % XMAS_BULBS.length]!,
      phase: (i + props.seed) % 3,
    }
  })
})
const wire = computed(() => `M${props.x1} ${props.y1} Q${(props.x1 + props.x2) / 2} ${(props.y1 + props.y2) / 2 + props.sag * 2} ${props.x2} ${props.y2}`)
const lit = computed(() => props.night > 0.25)
</script>

<template>
  <g class="xmas-lights" :class="{ lit }">
    <path :d="wire" fill="none" stroke="#2a3a2a" :stroke-width="r * 0.35" opacity="0.8" />
    <g v-for="(b, i) in bulbs" :key="i" :class="`xb xb${b.phase}`">
      <circle v-if="lit" :cx="b.x" :cy="b.y" :r="r * 2.6" :fill="b.color" opacity="0.28" />
      <circle :cx="b.x" :cy="b.y" :r="r" :fill="b.color" :opacity="lit ? 1 : 0.75" />
    </g>
  </g>
</template>

<style scoped>
.xmas-lights.lit .xb {
  animation: xb-blink 2.4s steps(1, end) infinite;
}
.xmas-lights.lit .xb1 {
  animation-delay: -0.8s;
}
.xmas-lights.lit .xb2 {
  animation-delay: -1.6s;
}
@keyframes xb-blink {
  0% {
    opacity: 1;
  }
  66% {
    opacity: 0.35;
  }
}
@media (prefers-reduced-motion: reduce) {
  .xmas-lights .xb {
    animation: none !important;
  }
}
:root.deskweb-reduce-motion .xmas-lights .xb {
  animation: none !important;
}
</style>
