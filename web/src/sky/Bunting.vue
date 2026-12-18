<script setup lang="ts">
// Bandeirinhas de festa junina num fio entre dois pontos, com a mesma curva das luzinhas de Natal (`sag`).
// Coordenadas de quem usa. As bandeirinhas balançam de leve; à noite escurecem com a cena.
import { computed } from 'vue'

const props = withDefaults(
  defineProps<{
    night: number
    x1: number
    y1: number
    x2: number
    y2: number
    sag?: number
    count?: number
    /** Tamanho da bandeirinha (mesma escala do raio das lâmpadas). */
    r?: number
    seed?: number
  }>(),
  { sag: 2, count: 8, r: 0.9, seed: 0 },
)

const COLORS = ['#e63946', '#f4c430', '#2a9df4', '#2fb36d', '#ff8c2a', '#d9468f'] as const

const flags = computed(() => {
  const { x1, y1, x2, y2, sag, count, r } = props
  const cx = (x1 + x2) / 2
  const cy = (y1 + y2) / 2 + sag * 2
  const w = r * 1.5
  const h = r * 2.6
  return Array.from({ length: count }, (_, i) => {
    const t = (i + 0.5) / count
    const u = 1 - t
    const x = u * u * x1 + 2 * u * t * cx + t * t * x2
    const y = u * u * y1 + 2 * u * t * cy + t * t * y2
    return { x, y, d: `M${-w} 0 L${w} 0 L${w} ${h} L0 ${h * 0.7} L${-w} ${h} Z`, color: COLORS[(i + props.seed) % COLORS.length]!, delay: ((i * 0.37) % 2.4).toFixed(2) }
  })
})
const wire = computed(() => `M${props.x1} ${props.y1} Q${(props.x1 + props.x2) / 2} ${(props.y1 + props.y2) / 2 + props.sag * 2} ${props.x2} ${props.y2}`)
</script>

<template>
  <g class="bunting" :opacity="1 - night * 0.45">
    <path :d="wire" fill="none" stroke="#5a4a3a" :stroke-width="r * 0.25" opacity="0.8" />
    <g v-for="(f, i) in flags" :key="i" :transform="`translate(${f.x} ${f.y})`">
      <path class="flag" :d="f.d" :fill="f.color" :style="{ animationDelay: `-${f.delay}s` }" />
    </g>
  </g>
</template>

<style scoped>
.flag {
  transform-box: fill-box;
  transform-origin: 50% 0;
  animation: sway 2.4s ease-in-out infinite alternate;
}
@keyframes sway {
  from {
    transform: rotate(-6deg);
  }
  to {
    transform: rotate(6deg);
  }
}
@media (prefers-reduced-motion: reduce) {
  .flag {
    animation: none;
  }
}
:global(:root.deskweb-reduce-motion) .flag {
  animation: none;
}
</style>
