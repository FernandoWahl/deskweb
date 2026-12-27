<script setup lang="ts">
// Os monitores no tamanho e na posição em que estão na mesa.
import { computed } from 'vue'
import type { Screen } from './app'
import { COLORS, nameOf, type Profile } from './profiles'

const props = defineProps<{ screens: Screen[]; selected?: string; titleOf: (screen: Screen) => string; profileOf: (screen: Screen) => Profile | undefined }>()
defineEmits<{ select: [id: string] }>()

const HEIGHT = 190
const WIDTH = 560
const all = computed(() => {
  const frames = props.screens.flatMap((s) => (s.frame ? [s.frame] : []))
  const x = Math.min(...frames.map((f) => f.x))
  const y = Math.min(...frames.map((f) => f.y))
  const width = Math.max(...frames.map((f) => f.x + f.width)) - x
  const height = Math.max(...frames.map((f) => f.y + f.height)) - y
  return { x, y, width, height, scale: Math.min(WIDTH / width, HEIGHT / height) }
})
const place = ({ frame }: Screen) => {
  if (!frame) return { position: 'static' as const, width: '160px', height: '90px' }
  const { x, y, scale } = all.value
  const px = (n: number) => `${Math.round(n * scale)}px`
  return { left: px(frame.x - x), top: px(frame.y - y), width: `calc(${px(frame.width)} - 6px)`, height: `calc(${px(frame.height)} - 6px)` }
}
const size = computed(() => {
  const { width, height, scale } = all.value
  return Number.isFinite(scale) ? { width: `${Math.round(width * scale)}px`, height: `${Math.round(height * scale)}px` } : {}
})
</script>

<template>
  <div class="map" :style="size">
    <button
      v-for="screen in screens" :key="screen.id" type="button" :data-screen="screen.id" :aria-pressed="screen.id === selected"
      :style="{ ...place(screen), '--tint': COLORS[profileOf(screen)?.color ?? 'gray'] }" @click="$emit('select', screen.id)"
    >
      <b>{{ screen.index }}</b>
      <span>{{ titleOf(screen) }}</span>
      <small>{{ nameOf(profileOf(screen)) }}</small>
    </button>
  </div>
</template>

<style scoped>
.map { position: relative; margin: 0 auto; }
button { position: absolute; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; padding: 4px; overflow: hidden; border: 1px solid color-mix(in srgb, var(--tint) 55%, transparent); border-radius: 8px; background: color-mix(in srgb, var(--tint) 14%, transparent); }
button[aria-pressed='true'] { border: 2px solid var(--accent); background: color-mix(in srgb, var(--tint) 30%, transparent); }
b { font-size: 20px; }
span, small { max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
</style>
