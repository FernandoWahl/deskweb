<script setup lang="ts">
// Fogueira de festa junina em (x, y), no chão. Chamas tremendo e brilho em volta; mais forte à noite.
withDefaults(defineProps<{ x: number; y: number; s?: number; night: number; paused?: boolean }>(), { s: 1, paused: false })
const uid = Math.random().toString(36).slice(2, 8)
</script>

<template>
  <g :transform="`translate(${x} ${y}) scale(${s})`" class="bonfire" :class="{ paused }">
    <defs>
      <radialGradient :id="`bonfire-${uid}`">
        <stop offset="0" stop-color="#ffb35c" stop-opacity="0.9" />
        <stop offset="1" stop-color="#ff8a2a" stop-opacity="0" />
      </radialGradient>
    </defs>
    <circle cx="0" cy="-3" :r="10" :fill="`url(#bonfire-${uid})`" :opacity="0.15 + night * 0.4" />
    <path d="M-4 0 L4 -2.2 M4 0 L-4 -2.2 M-3.2 0.2 L3.4 -1" stroke="#5b3a22" stroke-width="1.1" stroke-linecap="round" />
    <path class="flame f1" d="M-2.6 -1.2 Q-3 -4 -1 -6.5 Q-0.6 -4.4 0.4 -4 Q0.2 -6.8 1.6 -8.4 Q2.2 -5.6 3 -4.2 Q3.6 -2.6 2.6 -1.2 Z" fill="#ff7a1a" />
    <path class="flame f2" d="M-1.6 -1.3 Q-1.8 -3.6 -0.4 -5.2 Q0 -3.6 0.8 -3.4 Q1 -5 1.8 -5.8 Q2.4 -3.6 1.8 -1.3 Z" fill="#ffc43a" />
    <path class="flame f3" d="M-0.6 -1.4 Q-0.6 -2.8 0.3 -3.6 Q1 -2.6 0.8 -1.4 Z" fill="#fff1a8" />
    <circle v-for="k in 3" :key="k" class="spark" :class="`s${k}`" :cx="k - 2" cy="-6" r="0.35" fill="#ffd27a" />
  </g>
</template>

<style scoped>
.flame {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: flicker 0.9s ease-in-out infinite alternate;
}
.f2 {
  animation-duration: 0.7s;
  animation-delay: -0.3s;
}
.f3 {
  animation-duration: 0.55s;
}
.spark {
  animation: rise 2.2s ease-out infinite;
}
.s2 {
  animation-delay: -0.8s;
}
.s3 {
  animation-delay: -1.5s;
}
.paused .flame,
.paused .spark {
  animation: none;
}
@keyframes flicker {
  from {
    transform: scale(1, 1);
  }
  to {
    transform: scale(0.9, 1.12);
  }
}
@keyframes rise {
  from {
    transform: translate(0, 0);
    opacity: 1;
  }
  to {
    transform: translate(1.5px, -9px);
    opacity: 0;
  }
}
@media (prefers-reduced-motion: reduce) {
  .flame,
  .spark {
    animation: none;
  }
}
:global(:root.deskweb-reduce-motion) .flame,
:global(:root.deskweb-reduce-motion) .spark {
  animation: none;
}
</style>
