<script setup lang="ts">
// Guirlanda de Natal na porta: anel verde com bolinhas vermelhas e laço. Em torno de (x, y), raio `r`.
defineProps<{ x: number; y: number; r: number }>()
</script>

<template>
  <g class="xmas-wreath" :transform="`translate(${x} ${y})`">
    <circle :r="r" fill="none" stroke="#2f6b3a" :stroke-width="r * 0.55" />
    <circle :r="r" fill="none" stroke="#4f9a4f" :stroke-width="r * 0.22" stroke-dasharray="0.6 0.9" />
    <circle v-for="a in [30, 150, 270]" :key="a" :cx="Math.cos((a * Math.PI) / 180) * r" :cy="Math.sin((a * Math.PI) / 180) * r" :r="r * 0.2" fill="#d83a3a" />
    <path :d="`M0 ${r * 0.9} l${-r * 0.45} ${r * 0.45} M0 ${r * 0.9} l${r * 0.45} ${r * 0.45}`" stroke="#d83a3a" :stroke-width="r * 0.25" stroke-linecap="round" />
  </g>
</template>
