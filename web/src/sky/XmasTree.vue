<script setup lang="ts">
// Árvore de Natal pequena (na janela ou ao ar livre): pinheiro com bolinhas e estrela, acesa à noite.
// A base fica em (x, y) e a árvore sobe `h`.
import { computed } from 'vue'
import { XMAS_BULBS } from './holidays'

const props = defineProps<{ x: number; y: number; h: number; night: number }>()
const lit = computed(() => props.night > 0.25)
const w = computed(() => props.h * 0.62)
const balls = computed(() =>
  [
    [-0.18, -0.3],
    [0.16, -0.38],
    [-0.08, -0.55],
    [0.1, -0.66],
    [-0.22, -0.16],
    [0.24, -0.18],
  ].map(([fx, fy], i) => ({ x: fx! * props.h, y: fy! * props.h, color: XMAS_BULBS[i % XMAS_BULBS.length]! })),
)
</script>

<template>
  <g class="xmas-tree" :class="{ lit }" :transform="`translate(${x} ${y})`">
    <circle v-if="lit" :cy="-h * 0.45" :r="h * 0.7" fill="#ffd27a" opacity="0.16" />
    <rect :x="-h * 0.06" :y="-h * 0.1" :width="h * 0.12" :height="h * 0.1" fill="#5a3a22" />
    <path :d="`M0 ${-h} L${w / 2} ${-h * 0.1} L${-w / 2} ${-h * 0.1} Z`" fill="#2f7a3f" />
    <path :d="`M0 ${-h} L${w * 0.32} ${-h * 0.45} L${-w * 0.32} ${-h * 0.45} Z`" fill="#3a8c4a" />
    <circle v-for="(b, i) in balls" :key="i" :class="`tb tb${i % 3}`" :cx="b.x" :cy="b.y" :r="h * 0.055" :fill="b.color" />
    <path
      :d="`M0 ${-h * 1.1} l${h * 0.05} ${h * 0.09} l${h * 0.1} 0 l${-h * 0.08} ${h * 0.06} l${h * 0.03} ${h * 0.1} l${-h * 0.1} ${-h * 0.06} l${-h * 0.1} ${h * 0.06} l${h * 0.03} ${-h * 0.1} l${-h * 0.08} ${-h * 0.06} l${h * 0.1} 0 Z`"
      fill="#ffd84d"
    />
  </g>
</template>

<style scoped>
.xmas-tree.lit .tb {
  animation: tb-blink 3s steps(1, end) infinite;
}
.xmas-tree.lit .tb1 {
  animation-delay: -1s;
}
.xmas-tree.lit .tb2 {
  animation-delay: -2s;
}
@keyframes tb-blink {
  0% {
    opacity: 1;
  }
  70% {
    opacity: 0.4;
  }
}
@media (prefers-reduced-motion: reduce) {
  .xmas-tree .tb {
    animation: none !important;
  }
}
:root.deskweb-reduce-motion .xmas-tree .tb {
  animation: none !important;
}
</style>
