<script setup lang="ts">
// Coelho de Páscoa pulando de um lado para outro no chão, em volta de (x, y). Só de dia: à noite some.
// `range` é quanto anda para cada lado, nas coordenadas de quem usa.
withDefaults(defineProps<{ x: number; y: number; s?: number; range?: number; night: number; paused?: boolean; delay?: number }>(), {
  s: 1,
  range: 8,
  paused: false,
  delay: 0,
})
</script>

<template>
  <g v-if="night < 0.5" :transform="`translate(${x} ${y}) scale(${s})`" :opacity="1 - night * 1.6">
    <g class="bunny-walk" :class="{ paused }" :style="{ '--range': `${range}px`, animationDelay: `-${delay}s` }">
      <g class="bunny-hop" :style="{ animationDelay: `-${delay}s` }">
        <ellipse cx="-1.25" cy="-1.3" rx="0.42" ry="0.4" fill="#fbf8f2" />
        <ellipse cx="0" cy="-1.05" rx="1.35" ry="1" fill="#c9b49b" />
        <ellipse cx="0.55" cy="-0.25" rx="0.7" ry="0.28" fill="#b39d83" />
        <circle cx="1.15" cy="-2" r="0.72" fill="#c9b49b" />
        <ellipse cx="0.85" cy="-3.15" rx="0.22" ry="0.8" fill="#c9b49b" transform="rotate(-12 0.85 -3.15)" />
        <ellipse cx="1.3" cy="-3.1" rx="0.22" ry="0.8" fill="#bca78e" transform="rotate(8 1.3 -3.1)" />
        <ellipse cx="0.85" cy="-3.1" rx="0.09" ry="0.5" fill="#f1b7c0" transform="rotate(-12 0.85 -3.15)" />
        <circle cx="1.42" cy="-2.15" r="0.11" fill="#2b2118" />
        <circle cx="1.84" cy="-1.85" r="0.1" fill="#e58f9e" />
      </g>
    </g>
  </g>
</template>

<style scoped>
.bunny-walk {
  animation: walk 14s linear infinite;
}
.bunny-hop {
  animation: hop 0.7s ease-in-out infinite;
}
.paused,
.paused .bunny-hop {
  animation-play-state: paused;
}
@keyframes walk {
  0% {
    transform: translateX(calc(var(--range) * -1)) scaleX(1);
  }
  46% {
    transform: translateX(var(--range)) scaleX(1);
  }
  50% {
    transform: translateX(var(--range)) scaleX(-1);
  }
  96% {
    transform: translateX(calc(var(--range) * -1)) scaleX(-1);
  }
  100% {
    transform: translateX(calc(var(--range) * -1)) scaleX(1);
  }
}
@keyframes hop {
  0%,
  100% {
    transform: translateY(0);
  }
  50% {
    transform: translateY(-1.2px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .bunny-walk,
  .bunny-hop {
    animation: none;
  }
}
:global(:root.deskweb-reduce-motion) .bunny-walk,
:global(:root.deskweb-reduce-motion) .bunny-hop {
  animation: none;
}
</style>
