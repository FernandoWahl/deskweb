<script setup lang="ts">
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import type { DeskContext, SystemSnapshot, WidgetLayer, WidgetPlacement } from '../deskweb/types'
import ShortcutTile from './ShortcutTile.vue'
import WidgetHost from './WidgetHost.vue'
import { fits, moved, postToApp, rectOf, resized } from './layout'
import { optionsFor, widgetFor, type WidgetDefinition } from './registry'

// Camada de widgets por cima da página padrão. No modo "Editar widgets" mostra a grade e deixa
// arrastar (mover) e puxar o canto (redimensionar), sempre em quadros. Ao soltar numa posição
// válida, manda a disposição ao app, que grava para esta tela.
const props = defineProps<{ layer: WidgetLayer; system: SystemSnapshot; context: DeskContext | null }>()
const emit = defineEmits<{ layout: [items: WidgetPlacement[]]; done: []; options: [id: string]; remove: [id: string]; add: [] }>()

const items = ref<WidgetPlacement[]>([...props.layer.items])
const grid = computed(() => props.layer.grid)
const editing = computed(() => props.layer.editing)
/** Opacidade só dos widgets (Ajustes › Widgets). Editando posições, ficam inteiros. */
const widgetOpacity = computed(() => {
  const value = props.context?.settings?.widgetOpacity
  return typeof value === 'number' && Number.isFinite(value) ? Math.min(1, Math.max(0.2, value)) : 1
})

interface Drag {
  id: string
  mode: 'move' | 'resize'
  startX: number
  startY: number
  start: WidgetPlacement
  candidate: WidgetPlacement
  /** Onde o ponteiro segura o widget (fração dele, 0...1): vale também no quadro de outro tamanho da outra tela. */
  grabX: number
  grabY: number
  /** O ponteiro saiu desta tela: quem mostra onde cai é a outra (`layer.incoming`). */
  outside: boolean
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

function shortcutOf(item: WidgetPlacement) {
  return props.layer.shortcuts?.[item.id]
}

/** Clique num atalho (fora da edição): o app abre o app, a pasta ou o arquivo. */
function openShortcut(item: WidgetPlacement) {
  if (editing.value) return
  postToApp({ type: 'openShortcut', id: item.id })
}

/** `open` do manifesto do widget: o que um clique nele abre. */
function openOf(item: WidgetPlacement): string | undefined {
  return props.layer.definitions?.[item.widget]?.open
}

const INTERACTIVE = new Set(['A', 'BUTTON', 'INPUT', 'TEXTAREA', 'SELECT', 'LABEL'])

/** Clique no widget (fora da edição e fora de um link ou botão dele): abre o link ou o app do manifesto. */
function clickWidget(event: MouseEvent, item: WidgetPlacement) {
  const open = openOf(item)
  if (editing.value || !open || event.button !== 0) return
  const path = event.composedPath() as Element[]
  if (path.some((el) => el instanceof Element && (INTERACTIVE.has(el.tagName) || el.getAttribute?.('contenteditable') === 'true'))) return
  if (open.startsWith('app:')) postToApp({ type: 'openApp', id: open.slice(4) })
  else postToApp({ type: 'open', url: open })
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
  const r = rectOf(item, grid.value)
  drag.value = {
    id: item.id, mode, startX: event.clientX, startY: event.clientY, start: { ...item }, candidate: { ...item },
    grabX: (event.clientX - r.left) / r.width, grabY: (event.clientY - r.top) / r.height, outside: false,
  }
}

const isOutside = ({ clientX: x, clientY: y }: PointerEvent) => x < 0 || y < 0 || x >= window.innerWidth || y >= window.innerHeight

/** O arraste para outra tela acabou aqui: o app põe o widget lá ou desiste. */
function endCarry(drop: boolean) {
  if (!drag.value?.outside) return
  drag.value.outside = false
  postToApp({ type: 'carryEnd', drop })
}

function move(event: PointerEvent) {
  const d = drag.value
  if (!d) return
  const dx = event.clientX - d.startX
  const dy = event.clientY - d.startY
  if (d.mode === 'move' && isOutside(event)) {
    d.outside = true
    d.candidate = d.start
    postToApp({ type: 'carry', id: d.id, x: event.clientX, y: event.clientY, grabX: d.grabX, grabY: d.grabY })
    return
  }
  endCarry(false)
  if (d.mode === 'move') {
    d.candidate = moved(d.start, dx, dy, grid.value)
  } else {
    const def = definitionOf(d.start)
    const shortcut = !!shortcutOf(d.start)
    const min = def?.min ?? { w: 1, h: 1 }
    const max = def?.max ?? (shortcut ? { w: 2, h: 2 } : { w: grid.value.columns, h: grid.value.rows })
    d.candidate = resized(d.start, dx, dy, grid.value, min, max)
  }
}

function end(event: PointerEvent) {
  const d = drag.value
  if (!d) return
  endCarry(event.type === 'pointerup')
  drag.value = null
  const changed = ['x', 'y', 'w', 'h'].some((k) => d.candidate[k as keyof WidgetPlacement] !== d.start[k as keyof WidgetPlacement])
  if (!changed || !fits(d.candidate, items.value, grid.value)) return // inválido: volta para onde estava
  items.value = items.value.map((item) => (item.id === d.id ? d.candidate : item))
  postToApp({ type: 'layout', items: items.value })
  emit('layout', items.value)
}

function done() {
  endCarry(false)
  drag.value = null
  confirming.value = null
  postToApp({ type: 'doneEditing' })
  emit('done')
}

// Opções e remover em cada widget; Adicionar na barra. Quem abre a tela de Opções e o painel de adicionar é o app.
const confirming = ref<string | null>(null)

function hasOptions(item: WidgetPlacement): boolean {
  return Object.keys(props.layer.definitions?.[item.widget]?.defaults ?? {}).length > 0
}

function openOptions(item: WidgetPlacement) {
  confirming.value = null
  postToApp({ type: 'openOptions', id: item.id })
  emit('options', item.id)
}

// Primeiro clique arma, o segundo remove: nada de diálogo do navegador (travaria o WebView).
function remove(item: WidgetPlacement) {
  if (confirming.value !== item.id) {
    confirming.value = item.id
    return
  }
  confirming.value = null
  items.value = items.value.filter((i) => i.id !== item.id)
  postToApp({ type: 'removeWidget', id: item.id })
  emit('remove', item.id)
}

function add() {
  confirming.value = null
  postToApp({ type: 'addWidget' })
  emit('add')
}

const onKey = (event: KeyboardEvent) => {
  if (event.key !== 'Escape' || !editing.value) return
  if (confirming.value) confirming.value = null
  else done()
}
/** Previsão de 7 dias aberta: sem isto, o app abriria o menu do widget que está escondido embaixo do ponteiro. */
const root = ref<HTMLElement>()
const onMenu = (event: MouseEvent) => {
  if (editing.value || !document.documentElement.classList.contains('deskweb-forecast-open')) return
  const over = [...root.value!.querySelectorAll('.widget')].some((widget) => {
    const box = widget.getBoundingClientRect()
    return event.clientX >= box.left && event.clientX < box.right && event.clientY >= box.top && event.clientY < box.bottom
  })
  if (over) event.preventDefault()
}
onMounted(() => {
  window.addEventListener('keydown', onKey)
  window.addEventListener('contextmenu', onMenu)
})
onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKey)
  window.removeEventListener('contextmenu', onMenu)
})
</script>

<template>
  <div ref="root" class="layer" :class="{ editing }" :style="{ '--widget-opacity': String(widgetOpacity) }">
    <template v-if="editing">
      <div
        v-for="cell in cells"
        :key="cell.key"
        class="cell"
        :class="{ reserved: cell.reserved }"
        :style="styleOf({ x: cell.x, y: cell.y, w: 1, h: 1 })"
      />
      <div v-if="drag && !drag.outside" class="target" :class="{ invalid: !valid }" :style="styleOf(drag.candidate)" />
      <div v-if="layer.incoming?.spot" class="target" :style="styleOf(layer.incoming.spot)" />
      <p v-else-if="layer.incoming" class="full" role="status">{{ t('Sem espaço para este widget nesta tela') }}</p>
    </template>

    <div
      v-for="item in items"
      :key="item.id"
      class="widget"
      :class="{ dragging: drag?.id === item.id, outside: drag?.id === item.id && drag.outside, clickable: !editing && !!openOf(item) }"
      :style="styleOf(placementOf(item))"
      @click="clickWidget($event, item)"
      @pointerdown="begin($event, item, 'move')"
      @pointermove="move"
      @pointerup="end"
      @pointercancel="end"
    >
      <ShortcutTile
        v-if="shortcutOf(item)"
        :tile="shortcutOf(item)!"
        :width="sizeOf(placementOf(item)).width"
        :height="sizeOf(placementOf(item)).height"
        @click="openShortcut(item)"
      />
      <WidgetHost
        v-else-if="definitionOf(item)"
        :definition="definitionOf(item)!"
        :widget-props="{ size: sizeOf(placementOf(item)), options: optionsFor(definitionOf(item)!, item.options), system, context, format: fmt() }"
      />
      <div v-else class="unknown">Widget “{{ item.widget }}” não encontrado</div>
      <div v-if="editing" class="actions" @pointerdown.stop>
        <button v-if="hasOptions(item)" type="button" class="action" :title="t('Opções…')" :aria-label="t('Opções…')" @click.stop="openOptions(item)">
          <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="3" /><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" /></svg>
        </button>
        <button
          type="button"
          class="action remove"
          :class="{ armed: confirming === item.id }"
          :title="confirming === item.id ? t('Clique de novo para remover') : t('Remover da tela')"
          :aria-label="t('Remover da tela')"
          @click.stop="remove(item)"
        >
          <span v-if="confirming === item.id">{{ t('Remover?') }}</span>
          <svg v-else viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" /></svg>
        </button>
      </div>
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
      <button type="button" class="secondary" @click="add">+ {{ t('Adicionar widget') }}</button>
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
.full {
  position: absolute;
  top: 50%;
  left: 50%;
  z-index: 3;
  margin: 0;
  padding: 12px 20px;
  border-radius: 14px;
  background: rgba(20, 20, 24, 0.92);
  color: #ff8a80;
  font: 600 15px system-ui, sans-serif;
  transform: translate(-50%, -50%);
}
/* Widgets e atalhos recebem clique (links, botões); a camada em volta, não. */
.widget { position: absolute; pointer-events: auto; opacity: var(--widget-opacity, 1); transition: opacity 0.2s; }
.editing .widget { opacity: 1; }
/* Previsão de 7 dias aberta (SkyScene.vue). Só escondidos: os widgets seguem rodando. Editando, eles aparecem.
   Recortados, e não `visibility` ou `pointer-events`: o `all: initial` do Shadow DOM desfaz os dois, e o widget
   transparente continuaria a receber os cliques da régua. */
:global(:root.deskweb-forecast-open .layer:not(.editing) .widget) { opacity: 0; clip-path: inset(50%); transition: opacity 0.2s, clip-path 0s 0.2s; }
.widget.clickable { cursor: pointer; }
.editing .widget { cursor: grab; outline: 1px solid rgba(255, 255, 255, 0.35); outline-offset: 2px; border-radius: 18px; }
.editing .widget.dragging { cursor: grabbing; opacity: 0.85; z-index: 2; transition: none; }
.editing .widget.dragging.outside { opacity: 0.35; }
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
.toolbar button.secondary { background: rgba(255, 255, 255, 0.14); }
/* Opções e remover no canto de cima de cada widget, fora do conteúdo dele. */
.actions {
  position: absolute;
  top: -10px;
  right: -10px;
  z-index: 4; /* acima da barra do topo, que cobre a primeira linha */
  display: flex;
  gap: 6px;
}
.editing .widget.dragging .actions { opacity: 0; }
.action {
  display: grid;
  place-items: center;
  min-width: 26px;
  height: 26px;
  padding: 0;
  border: 1px solid rgba(255, 255, 255, 0.2);
  border-radius: 13px;
  background: rgba(30, 32, 38, 0.92);
  color: #fff;
  box-shadow: 0 1px 4px rgba(0, 0, 0, 0.5);
  cursor: pointer;
  font: 500 12px Inter, -apple-system, sans-serif;
}
.action svg { width: 14px; height: 14px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
.action:hover { background: rgba(60, 62, 70, 0.95); }
.action.remove:hover, .action.remove.armed { background: #ff453a; border-color: #ff453a; }
.action.remove.armed { padding: 0 10px; }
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
