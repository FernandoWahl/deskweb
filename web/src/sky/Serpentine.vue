<script setup lang="ts">
// Carnaval: serpentinas penduradas num fio entre dois pontos (mesma curva das luzinhas de Natal, `sag`) e confete
// espalhado em volta. Coordenadas de quem usa; à noite escurece com a cena.
import { computed } from 'vue'
import { CARNIVAL_COLORS } from './holidays'

const props = withDefaults(
  defineProps<{
    night: number
    x1: number
    y1: number
    x2: number
    y2: number
    sag?: number
    count?: number
    /** Escala (mesma do raio das lâmpadas). */
    r?: number
    seed?: number
  }>(),
  { sag: 2, count: 8, r: 0.9, seed: 0 },
)

function curve(t: number): { x: number; y: number } {
  const { x1, y1, x2, y2, sag } = props
  const cx = (x1 + x2) / 2
  const cy = (y1 + y2) / 2 + sag * 2
  const u = 1 - t
  return { x: u * u * x1 + 2 * u * t * cx + t * t * x2, y: u * u * y1 + 2 * u * t * cy + t * t * y2 }
}

const streamers = computed(() => {
  const { count, r, seed } = props
  return Array.from({ length: count }, (_, i) => {
    const { x, y } = curve((i + 0.5) / count)
    const len = r * (3.2 + ((i * 7 + seed * 3) % 5) * 0.55)
    const w = r * 0.55
    const d = `M0 0 C${w} ${len * 0.25} ${-w} ${len * 0.5} 0 ${len * 0.62} S${w} ${len * 0.9} ${w * 0.3} ${len}`
    return { x, y, d, color: CARNIVAL_COLORS[(i + seed) % CARNIVAL_COLORS.length]!, delay: ((i * 0.53) % 3).toFixed(2) }
  })
})

/** Confete: pontinhos semeados ao longo do fio e caindo um pouco abaixo dele. */
const confetti = computed(() => {
  const { r, seed, count } = props
  let state = (seed + 1) * 9301
  const rand = () => ((state = (state * 16807) % 2147483647) / 2147483647)
  return Array.from({ length: count * 4 }, (_, i) => {
    const { x, y } = curve(rand())
    return {
      x: x + (rand() - 0.5) * r * 2,
      y: y + rand() * r * 5,
      size: r * (0.28 + rand() * 0.2),
      angle: Math.round(rand() * 180),
      color: CARNIVAL_COLORS[(i + seed) % CARNIVAL_COLORS.length]!,
    }
  })
})
const wire = computed(() => `M${props.x1} ${props.y1} Q${(props.x1 + props.x2) / 2} ${(props.y1 + props.y2) / 2 + props.sag * 2} ${props.x2} ${props.y2}`)
</script>

<template>
  <g class="serpentine" :opacity="1 - night * 0.15">
    <path :d="wire" fill="none" stroke="#5a4a3a" :stroke-width="r * 0.2" opacity="0.7" />
    <g v-for="(s, i) in streamers" :key="i" :transform="`translate(${s.x} ${s.y})`">
      <path class="streamer" :d="s.d" fill="none" :stroke="s.color" :stroke-width="r * 0.4" stroke-linecap="round" :style="{ animationDelay: `-${s.delay}s` }" />
    </g>
    <rect
      v-for="(c, i) in confetti"
      :key="`c${i}`"
      :x="c.x - c.size / 2"
      :y="c.y - c.size / 2"
      :width="c.size"
      :height="c.size * 0.6"
      :fill="c.color"
      :transform="`rotate(${c.angle} ${c.x} ${c.y})`"
    />
  </g>
</template>

<style scoped>
.streamer {
  transform-box: fill-box;
  transform-origin: 50% 0;
  animation: sway 3s ease-in-out infinite alternate;
}
@keyframes sway {
  from {
    transform: rotate(-8deg);
  }
  to {
    transform: rotate(8deg);
  }
}
@media (prefers-reduced-motion: reduce) {
  .streamer {
    animation: none;
  }
}
:global(:root.deskweb-reduce-motion) .streamer {
  animation: none;
}
</style>
