<script setup lang="ts">
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import type { DeskContext, SystemSnapshot, WidgetLayer, WidgetPlacement } from '../deskweb/types'
import WidgetHost from './WidgetHost.vue'
import { fits, moved, postToApp, rectOf, resized } from './layout'
import { optionsFor, widgetFor, type WidgetDefinition } from './registry'

// Camada de widgets por cima da página padrão. No modo "Editar widgets" mostra a grade e deixa
// arrastar (mover) e puxar o canto (redimensionar), sempre em quadros. Ao soltar numa posição
// válida, manda a disposição ao app, que grava para esta tela.
const props = defineProps<{ layer: WidgetLayer; system: SystemSnapshot; context: DeskContext | null }>()
const emit = defineEmits<{ layout: [items: WidgetPlacement[]]; done: [] }>()

const items = ref<WidgetPlacement[]>([...props.layer.items])
const grid = computed(() => props.layer.grid)
const editing = computed(() => props.layer.editing)

interface Drag {
  id: string
  mode: 'move' | 'resize'
  startX: number
  startY: number
  start: WidgetPlacement
  candidate: WidgetPlacement
}
const drag = ref<Drag | null>(null)

// O app é a fonte da verdade, mas não durante um arraste (senão o widget pularia de volta).
watch(
  () => props.layer.items,
  (next) => {
    if (!drag.value) items.value = [...next]
  },
)

const valid = computed(() => !drag.value || fits(drag.value.candidate, items.value, grid.value))

const cells = computed(() => {
  if (!editing.value) return []
  const list: { key: string; x: number; y: number; reserved: boolean }[] = []
  const r = grid.value.reserved
  for (let y = 0; y < grid.value.rows; y++) {
    for (let x = 0; x < grid.value.columns; x++) {
      const reserved = !!r && x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
      list.push({ key: `${x}-${y}`, x, y, reserved })
    }
  }
  return list
})

function definitionOf(item: WidgetPlacement): WidgetDefinition | undefined {
  return widgetFor(item.widget, props.layer.definitions ?? undefined)
}

function placementOf(item: WidgetPlacement): WidgetPlacement {
  return drag.value?.id === item.id ? drag.value.candidate : item
}

function styleOf(item: Pick<WidgetPlacement, 'x' | 'y' | 'w' | 'h'>) {
  const r = rectOf(item, grid.value)
  return { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px` }
}

function sizeOf(item: WidgetPlacement) {
  const r = rectOf(item, grid.value)
  return { cols: item.w, rows: item.h, width: r.width, height: r.height }
}

function begin(event: PointerEvent, item: WidgetPlacement, mode: Drag['mode']) {
  if (!editing.value || event.button !== 0) return
  event.preventDefault()
  ;(event.currentTarget as HTMLElement).setPointerCapture(event.pointerId)
  drag.value = { id: item.id, mode, startX: event.clientX, startY: event.clientY, start: { ...item }, candidate: { ...item } }
}

function move(event: PointerEvent) {
  const d = drag.value
  if (!d) return
  const dx = event.clientX - d.startX
  const dy = event.clientY - d.startY
  if (d.mode === 'move') {
    d.candidate = moved(d.start, dx, dy, grid.value)
  } else {
    const def = definitionOf(d.start)
    const min = def?.min ?? { w: 1, h: 1 }
    const max = def?.max ?? { w: grid.value.columns, h: grid.value.rows }
    d.candidate = resized(d.start, dx, dy, grid.value, min, max)
  }
}

function end() {
  const d = drag.value
  if (!d) return
  drag.value = null
  const changed = ['x', 'y', 'w', 'h'].some((k) => d.candidate[k as keyof WidgetPlacement] !== d.start[k as keyof WidgetPlacement])
  if (!changed || !fits(d.candidate, items.value, grid.value)) return // inválido: volta para onde estava
  items.value = items.value.map((item) => (item.id === d.id ? d.candidate : item))
  postToApp({ type: 'layout', items: items.value })
  emit('layout', items.value)
}

function done() {
  drag.value = null
  postToApp({ type: 'doneEditing' })
  emit('done')
}

const onKey = (event: KeyboardEvent) => {
  if (event.key === 'Escape' && editing.value) done()
}
onMounted(() => window.addEventListener('keydown', onKey))
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))
</script>

<template>
  <div class="layer" :class="{ editing }">
    <template v-if="editing">
      <div
        v-for="cell in cells"
        :key="cell.key"
        class="cell"
        :class="{ reserved: cell.reserved }"
        :style="styleOf({ x: cell.x, y: cell.y, w: 1, h: 1 })"
      />
      <div v-if="drag" class="target" :class="{ invalid: !valid }" :style="styleOf(drag.candidate)" />
    </template>

    <div
      v-for="item in items"
      :key="item.id"
      class="widget"
      :class="{ dragging: drag?.id === item.id }"
      :style="styleOf(placementOf(item))"
      @pointerdown="begin($event, item, 'move')"
      @pointermove="move"
      @pointerup="end"
      @pointercancel="end"
    >
      <WidgetHost
        v-if="definitionOf(item)"
        :definition="definitionOf(item)!"
        :widget-props="{ size: sizeOf(placementOf(item)), options: optionsFor(definitionOf(item)!, item.options), system, context, format: fmt() }"
      />
      <div v-else class="unknown">Widget “{{ item.widget }}” não encontrado</div>
      <div
        v-if="editing"
        class="handle"
        :title="t('Redimensionar')"
        @pointerdown.stop="begin($event, item, 'resize')"
        @pointermove="move"
        @pointerup="end"
        @pointercancel="end"
      />
    </div>

    <div v-if="editing" class="toolbar" :class="{ faded: drag }">
      <span>{{ t('Editando widgets · arraste para mover, puxe o canto para mudar o tamanho') }}</span>
      <button type="button" @click="done">{{ t('Concluir') }}</button>
    </div>
  </div>
</template>

<style scoped>
.layer {
  position: fixed;
  inset: 0;
  z-index: 5;
  pointer-events: none;
}
.layer.editing { pointer-events: auto; background: rgba(0, 0, 0, 0.25); }
.cell {
  position: absolute;
  border-radius: 12px;
  border: 1px dashed rgba(255, 255, 255, 0.22);
  background: rgba(255, 255, 255, 0.03);
}
.cell.reserved {
  border-style: solid;
  border-color: rgba(255, 255, 255, 0.08);
  background: repeating-linear-gradient(45deg, rgba(255, 255, 255, 0.06) 0 6px, transparent 6px 12px);
}
.target {
  position: absolute;
  border-radius: 18px;
  border: 2px solid #30d158;
  background: rgba(48, 209, 88, 0.12);
}
.target.invalid { border-color: #ff453a; background: rgba(255, 69, 58, 0.14); }
.widget { position: absolute; }
.editing .widget { cursor: grab; outline: 1px solid rgba(255, 255, 255, 0.35); outline-offset: 2px; border-radius: 18px; }
.editing .widget.dragging { cursor: grabbing; opacity: 0.85; z-index: 2; transition: none; }
.editing .widget :deep(.host) { pointer-events: none; }
.handle {
  position: absolute;
  right: -6px;
  bottom: -6px;
  width: 18px;
  height: 18px;
  border-radius: 50%;
  background: #fff;
  box-shadow: 0 1px 4px rgba(0, 0, 0, 0.5);
  cursor: nwse-resize;
}
.unknown {
  display: grid;
  place-items: center;
  height: 100%;
  border-radius: 18px;
  border: 1px dashed rgba(255, 255, 255, 0.3);
  color: rgba(255, 255, 255, 0.6);
  font: 12px Inter, -apple-system, sans-serif;
}
/* No alto, logo abaixo da barra de menu: embaixo fica o Dock. */
.toolbar {
  position: absolute;
  left: 50%;
  top: 44px;
  z-index: 3;
  transition: opacity 0.2s;
  transform: translateX(-50%);
  display: flex;
  align-items: center;
  gap: 16px;
  padding: 10px 12px 10px 18px;
  border-radius: 999px;
  background: rgba(20, 22, 28, 0.85);
  border: 1px solid rgba(255, 255, 255, 0.14);
  backdrop-filter: blur(16px);
  color: rgba(255, 255, 255, 0.85);
  font: 13px Inter, -apple-system, sans-serif;
  white-space: nowrap;
}
.toolbar.faded { opacity: 0.15; pointer-events: none; }
.toolbar button {
  border: 0;
  border-radius: 999px;
  padding: 6px 14px;
  background: #0a84ff;
  color: #fff;
  font: 500 13px Inter, -apple-system, sans-serif;
  cursor: pointer;
}
</style>
