<script setup lang="ts">
import { computed } from 'vue'
import type { ShortcutTile } from '../deskweb/types'

// Atalho de app, pasta ou arquivo na mesa: ícone do Finder e nome, como na mesa do macOS.
const props = defineProps<{ tile: ShortcutTile; width: number; height: number }>()

/** Ícone proporcional ao quadro, com espaço para o nome embaixo. */
const iconSize = computed(() => Math.max(24, Math.min(props.width * 0.62, props.height - 34)))
</script>

<template>
  <div class="tile" :class="{ missing: tile.missing }" :title="tile.name">
    <img v-if="tile.icon" class="icon" :src="tile.icon" alt="" :style="{ width: `${iconSize}px`, height: `${iconSize}px` }" draggable="false" />
    <div v-else class="icon placeholder" :style="{ width: `${iconSize}px`, height: `${iconSize}px` }">?</div>
    <span class="name">{{ tile.name }}</span>
  </div>
</template>

<style scoped>
.tile {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 6px;
  width: 100%;
  height: 100%;
  border-radius: 18px;
  cursor: default;
  user-select: none;
  transition: background 0.15s;
}
.tile:hover { background: rgba(255, 255, 255, 0.12); }
.tile:active { background: rgba(255, 255, 255, 0.2); }
.icon { object-fit: contain; filter: drop-shadow(0 2px 6px rgba(0, 0, 0, 0.35)); }
.placeholder {
  display: grid;
  place-items: center;
  border-radius: 22%;
  border: 1px dashed rgba(255, 255, 255, 0.5);
  color: rgba(255, 255, 255, 0.7);
  font: 600 20px Inter, -apple-system, sans-serif;
}
.name {
  max-width: 100%;
  padding: 1px 6px;
  overflow: hidden;
  border-radius: 4px;
  color: #fff;
  font: 500 12px/1.25 Inter, -apple-system, sans-serif;
  text-align: center;
  text-overflow: ellipsis;
  text-shadow: 0 1px 3px rgba(0, 0, 0, 0.8);
  white-space: nowrap;
}
.missing { opacity: 0.55; }
</style>
