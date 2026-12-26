<script setup lang="ts">
// A prévia do papel de parede com os widgets por cima, em quadros.
import type { ThemeCard } from './app'
import ScenePreview from './ScenePreview.vue'

defineProps<{ theme: ThemeCard }>()
// Grade de uma tela comum; só para desenhar.
const COLUMNS = 14
const ROWS = 8
const place = (b: ThemeCard['blocks'][number]) => ({
  left: `${(b.x / COLUMNS) * 100}%`,
  top: `${(b.y / ROWS) * 100}%`,
  width: `calc(${(b.w / COLUMNS) * 100}% - 3px)`,
  height: `calc(${(b.h / ROWS) * 100}% - 3px)`,
})
</script>

<template>
  <div class="theme-preview" aria-hidden="true">
    <ScenePreview :url="theme.preview" />
    <span v-for="(block, index) in theme.blocks" :key="index" :style="place(block)" />
  </div>
</template>

<style scoped>
.theme-preview { position: relative; overflow: hidden; border-radius: 6px; }
span { position: absolute; margin: 3px 0 0 3px; border: 1px solid rgb(255 255 255 / 35%); border-radius: 3px; background: rgb(0 0 0 / 45%); }
</style>
