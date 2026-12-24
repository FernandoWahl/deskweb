<script setup lang="ts">
// Miniatura da tela: a grade, o espaço dos ícones da mesa e cada widget no lugar e no tamanho dele.
import type { WidgetGrid } from '../deskweb/types'
import { t } from '../i18n/messages'
import type { PlacedWidget } from './widgets'

defineProps<{ grid: WidgetGrid; items: PlacedWidget[]; titleOf: (item: PlacedWidget) => string }>()
const place = (item: Pick<PlacedWidget, 'x' | 'y' | 'w' | 'h'>) => ({ gridArea: `${item.y + 1} / ${item.x + 1} / span ${item.h} / span ${item.w}` })
</script>

<template>
  <div
    class="map" role="img" :aria-label="items.map(titleOf).join(', ') || t('Nenhum widget nesta tela.')"
    :style="{ gridTemplate: `repeat(${grid.rows}, 1fr) / repeat(${grid.columns}, 1fr)`, aspectRatio: `${grid.columns} / ${grid.rows}`, '--step': `${100 / grid.columns}% ${100 / grid.rows}%` }"
  >
    <span v-if="grid.reserved" class="reserved" :style="place(grid.reserved)" :title="t('Espaço dos ícones da mesa')" />
    <span v-for="item in items" :key="item.id" class="item" :style="place(item)" :title="`${titleOf(item)} · ${item.w} × ${item.h}`">
      <span>{{ titleOf(item) }}</span>
    </span>
  </div>
</template>

<style scoped>
.map { display: grid; max-width: 100%; height: 190px; margin: 0 auto; overflow: hidden; border-radius: 8px; background: linear-gradient(rgb(46 92 153), rgb(115 158 204)); }
.map > * { min-width: 0; min-height: 0; margin: 1.5px; border-radius: 5px; }
.reserved { border: 1px dashed rgb(255 255 255 / 50%); background: rgb(255 255 255 / 8%); }
.item { display: grid; place-items: center; overflow: hidden; border: 1px solid rgb(255 255 255 / 35%); background: rgb(0 0 0 / 35%); color: #fff; font-size: 9px; }
.item span { max-width: 100%; padding: 0 3px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
</style>
