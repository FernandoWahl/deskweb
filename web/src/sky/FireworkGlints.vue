<script setup lang="ts">
// Réveillon no Mar e no Lago: o clarão colorido dos fogos refletido na água, em faixas que piscam
// em cores diferentes. `water` é a linha d'água no espaço da paisagem (1440 × 340).
const props = defineProps<{ water: number }>()

const COLORS = ['#ffd36e', '#ff6b6b', '#7ee0ff', '#b48bff', '#8dff9a'] as const
const columns = [0.14, 0.3, 0.47, 0.63, 0.8, 0.93].map((fx, c) =>
  Array.from({ length: 5 }, (_, k) => ({
    x: fx * 1440 - (14 + k * 9) / 2,
    y: props.water + 6 + k * k * 2.2 + k * 5,
    w: 14 + k * 9,
    color: COLORS[(c + k) % COLORS.length]!,
    delay: ((c * 0.53 + k * 0.21) % 1.7).toFixed(2),
  })),
)
</script>

<template>
  <g class="fw-glints">
    <template v-for="(col, c) in columns" :key="c">
      <rect v-for="(g, k) in col" :key="k" class="fw-glint" :x="g.x" :y="g.y" :width="g.w" height="2" rx="1" :fill="g.color" :style="{ animationDelay: `-${g.delay}s` }" />
    </template>
  </g>
</template>

<style scoped>
.fw-glint {
  opacity: 0;
  animation: fw-flash 1.7s ease-out infinite;
}
@keyframes fw-flash {
  0% {
    opacity: 0;
  }
  12% {
    opacity: 0.85;
  }
  100% {
    opacity: 0;
  }
}
@media (prefers-reduced-motion: reduce) {
  .fw-glint {
    animation: none;
    opacity: 0.4;
  }
}
:root.deskweb-reduce-motion .fw-glint {
  animation: none;
  opacity: 0.4;
}
</style>
