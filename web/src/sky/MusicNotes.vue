<script setup lang="ts">
// Notas musicais saindo de uma casa ou janela enquanto toca música no Mac (context.nowPlaying.playing), como em
// desenho animado: uma fita ondulada tracejada e colcheias que saem balançando e somem. Saem na diagonal, não para
// cima, para não se confundirem com a fumaça da chaminé.
// Desenhado em torno de (0, 0) e subindo uns 20 de altura; quem usa põe dentro do grupo da casa (com a escala dela)
// ou passa `x`, `y`, `sx` e `scale` para usar direto no SVG da paisagem.
import { computed } from 'vue'

const props = withDefaults(
  defineProps<{
    night: number
    x?: number
    y?: number
    /** Tamanho: 1 = notas de uns 3,5 de altura no espaço de quem usa. */
    scale?: number
    /** Correção da largura do SVG esticado (1440 / largura da tela) quando usado fora de um grupo já corrigido. */
    sx?: number
    /** Para que lado a fita se inclina. */
    dir?: 1 | -1
    /** Desencontra as casas para as notas não saírem todas juntas. */
    seed?: number
    /** Inclinação da fita em graus (negativo: para cima e para a esquerda). Sem ela, sobe só 25° acima do horizonte, para o lado de `dir`. */
    tilt?: number
  }>(),
  { x: 0, y: 0, scale: 1, sx: 1, dir: 1, seed: 0, tilt: undefined },
)

const ink = computed(() => (props.night > 0.5 ? '#ffe7a0' : '#352a45'))
const halo = computed(() => (props.night > 0.5 ? '#5a3d12' : '#ffffff'))
/** Uma colcheia sozinha ou duas ligadas, cada uma com seu atraso e balanço. */
const NOTES = [
  { double: false, delay: 0, dx: 2.6 },
  { double: true, delay: 1.15, dx: -2.2 },
  { double: false, delay: 2.3, dx: 3.2 },
  { double: true, delay: 3.45, dx: 0.8 },
] as const
/** Diagonal padrão: 25° acima do horizonte (a rotação conta a partir da vertical: 90 − 25). */
const DEFAULT_TILT = 90 - 25
const angle = computed(() => props.tilt ?? DEFAULT_TILT * props.dir)
/** Desfaz a maior parte da inclinação nas notas, para elas ficarem quase em pé ao longo da diagonal. */
const upright = computed(() => `rotate(${(-angle.value * props.dir * 0.8).toFixed(1)})`)
const shift = computed(() => ((props.seed * 0.73) % 4.6).toFixed(2))
</script>

<template>
  <g class="music-notes" :transform="`translate(${x} ${y}) rotate(${angle}) scale(${sx * scale * dir} ${scale})`">
    <path
      class="mn-wave"
      d="M0 0 C2.6 -2 -2.6 -4 0 -6 S2.6 -10 0 -12 S-2.6 -16 0 -18 S2.6 -22 0.6 -23"
      fill="none"
      :stroke="ink"
      stroke-width="0.5"
      stroke-linecap="round"
      stroke-dasharray="1.7 1.5"
      :style="{ animationDelay: `-${shift}s` }"
    />
    <g
      v-for="(n, i) in NOTES"
      :key="i"
      class="mn-note"
      :style="{ '--dx': `${n.dx}px`, '--back': `${(-n.dx * 0.7).toFixed(2)}px`, animationDelay: `-${(n.delay + Number(shift)).toFixed(2)}s` }"
    >
      <g :transform="upright">
      <template v-if="n.double">
        <ellipse cx="0" cy="0" rx="0.95" ry="0.7" transform="rotate(-24)" :fill="ink" :stroke="halo" stroke-width="0.35" paint-order="stroke" />
        <ellipse cx="2.6" cy="-0.6" rx="0.95" ry="0.7" transform="rotate(-24 2.6 -0.6)" :fill="ink" :stroke="halo" stroke-width="0.35" paint-order="stroke" />
        <path d="M0.85 -0.3 L0.85 -3.7 M3.45 -0.9 L3.45 -4.3" :stroke="ink" stroke-width="0.4" />
        <path d="M0.85 -3.7 L3.45 -4.3 L3.45 -3.5 L0.85 -2.9 Z" :fill="ink" />
      </template>
      <template v-else>
        <ellipse cx="0" cy="0" rx="0.95" ry="0.7" transform="rotate(-24)" :fill="ink" :stroke="halo" stroke-width="0.35" paint-order="stroke" />
        <path d="M0.85 -0.3 L0.85 -3.8" :stroke="ink" stroke-width="0.4" />
        <path d="M0.85 -3.8 Q2.6 -3.1 2.5 -1.4" fill="none" :stroke="ink" stroke-width="0.45" stroke-linecap="round" />
      </template>
      </g>
    </g>
  </g>
</template>

<style scoped>
.mn-wave {
  opacity: 0.5;
  animation: mn-flow 1.4s linear infinite;
}
@keyframes mn-flow {
  to {
    stroke-dashoffset: -6.4;
  }
}
.mn-note {
  opacity: 0;
  animation: mn-rise 4.6s ease-in-out infinite;
}
@keyframes mn-rise {
  0% {
    transform: translate(0, 0) scale(0.45) rotate(0deg);
    opacity: 0;
  }
  12% {
    opacity: 1;
  }
  32% {
    transform: translate(var(--dx), -6px) scale(0.9) rotate(-12deg);
  }
  58% {
    transform: translate(var(--back), -12px) scale(1) rotate(10deg);
  }
  82% {
    opacity: 0.9;
  }
  100% {
    transform: translate(var(--dx), -20px) scale(1.05) rotate(-6deg);
    opacity: 0;
  }
}
@media (prefers-reduced-motion: reduce) {
  .mn-wave,
  .mn-note {
    animation: none;
  }
}
:root.deskweb-reduce-motion .mn-wave,
:root.deskweb-reduce-motion .mn-note {
  animation: none;
}
</style>
