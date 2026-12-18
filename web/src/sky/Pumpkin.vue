<script setup lang="ts">
// Abóbora de Halloween com cara entalhada, apoiada no chão em (x, y). À noite a vela acende por dentro.
import { computed } from 'vue'

const props = withDefaults(defineProps<{ x: number; y: number; s?: number; night: number }>(), { s: 1 })
const lit = computed(() => props.night > 0.25)
</script>

<template>
  <g :transform="`translate(${x} ${y}) scale(${s})`" class="pumpkin" :class="{ lit }">
    <circle v-if="lit" cx="0" cy="-1" r="3.4" fill="#ffb347" opacity="0.22" />
    <ellipse cx="0" cy="-1" rx="1.9" ry="1.25" fill="#e8731c" />
    <path d="M-0.65 -2.2 Q0 -0.95 0.65 -2.2 M0 -2.25 L0 0.2" fill="none" stroke="#b9530f" stroke-width="0.22" />
    <path d="M0 -2.2 Q0.1 -2.8 0.5 -2.95" fill="none" stroke="#4d6b2a" stroke-width="0.35" stroke-linecap="round" />
    <g :fill="lit ? '#ffd970' : '#5a2a08'">
      <path d="M-1.1 -1.45 L-0.55 -1.45 L-0.82 -1.9 Z" />
      <path d="M0.55 -1.45 L1.1 -1.45 L0.82 -1.9 Z" />
      <path d="M-1.15 -0.75 Q0 -0.05 1.15 -0.75 L0.7 -0.55 L0.45 -0.8 L0.15 -0.5 L-0.15 -0.8 L-0.45 -0.5 L-0.7 -0.8 Z" />
    </g>
  </g>
</template>

<style scoped>
.pumpkin.lit g {
  animation: candle 2.6s ease-in-out infinite alternate;
}
@keyframes candle {
  from {
    opacity: 1;
  }
  to {
    opacity: 0.75;
  }
}
</style>
