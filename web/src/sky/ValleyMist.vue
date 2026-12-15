<script setup lang="ts">
// Neblina rasa nos vales (dentro do SVG da paisagem, entre as camadas): faixas de nuvens baixas e paradas.
// Só a opacidade muda, então custa quase nada: nenhuma animação por quadro.
import { computed } from 'vue'
import { seeded } from './geometry'

const props = defineProps<{
  /** `back`: entre a serra do fundo e a do meio; `mid`: entre a do meio e a da frente. */
  part: 'back' | 'mid'
  /** 0 a 1 (ver `valleyMist`). */
  level: number
  /** 0 de dia, 1 com a noite fechada. */
  night: number
  /** Altura do sol: perto do nascer a neblina fica rosada. */
  sunAltitude: number
}>()

const uid = Math.random().toString(36).slice(2, 8)
/** Faixa (no espaço 1440×340 da paisagem) e os bancos de neblina sorteados uma vez. */
const band = computed(() => (props.part === 'back' ? { y: 196, h: 60 } : { y: 262, h: 58 }))
const banks = computed(() => {
  const rand = seeded(props.part === 'back' ? 41 : 97)
  return Array.from({ length: 7 }, (_, i) => ({
    cx: (i / 6) * 1440 + (rand() - 0.5) * 160,
    rx: 170 + rand() * 170,
    ry: band.value.h * (0.45 + rand() * 0.35),
    cy: band.value.y + (rand() - 0.5) * band.value.h * 0.5,
    o: 0.55 + rand() * 0.45,
  }))
})
type RGB = [number, number, number]
const mix = (a: RGB, b: RGB, t: number): RGB => a.map((v, i) => Math.round(v + (b[i]! - v) * t)) as RGB
/** Azulada antes do sol, rosada no nascer, branca depois. */
const color = computed(() => {
  const dawn = Math.max(0, 1 - Math.abs(props.sunAltitude - 1) / 5)
  const c = mix(mix([238, 242, 248], [252, 226, 214], dawn), [120, 132, 160], Math.min(1, props.night * 1.2))
  return `rgb(${c[0]}, ${c[1]}, ${c[2]})`
})
</script>

<template>
  <g v-if="level > 0" class="valley-mist" :style="{ opacity: level * (part === 'back' ? 0.55 : 0.7) }" aria-hidden="true">
    <defs>
      <radialGradient :id="`mist-${uid}`">
        <stop offset="0" :stop-color="color" stop-opacity="0.9" />
        <stop offset="0.6" :stop-color="color" stop-opacity="0.45" />
        <stop offset="1" :stop-color="color" stop-opacity="0" />
      </radialGradient>
      <linearGradient :id="`mistband-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="color" stop-opacity="0" />
        <stop offset="0.55" :stop-color="color" stop-opacity="0.5" />
        <stop offset="1" :stop-color="color" stop-opacity="0.15" />
      </linearGradient>
    </defs>
    <rect x="0" :y="band.y - band.h / 2" width="1440" :height="band.h" :fill="`url(#mistband-${uid})`" />
    <ellipse v-for="(b, i) in banks" :key="i" :cx="b.cx" :cy="b.cy" :rx="b.rx" :ry="b.ry" :opacity="b.o" :fill="`url(#mist-${uid})`" />
  </g>
</template>

<style scoped>
.valley-mist {
  transition: opacity 20s ease;
}
</style>
