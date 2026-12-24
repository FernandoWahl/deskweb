<script setup lang="ts">
// "Adicionar widgets" (WidgetPickerPanel.swift): fica aberta enquanto a pessoa adiciona e fecha com a edição.
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { addWidget, closeWindow, editWidgets, openSettingsAt, openWidgetOptions, readWidgets } from './app'
import { useArguments } from './window'
import WidgetPreview from './WidgetPreview.vue'
import { matches, useRefresh, type LibraryWidget, type WidgetsView } from './widgets'

const view = ref<WidgetsView>()
const screen = ref('')
const query = ref('')
const message = ref<{ text: string; bad: boolean }>()

const current = computed(() => view.value?.screens.find((s) => s.screen.id === screen.value))
const all = computed(() => (view.value?.library ?? []).filter((w) => w.manifest))
const shown = computed(() => all.value.filter((w) => matches(query.value, `${t(w.title)} ${t(w.manifest!.description)}`)))
const title = computed(() =>
  view.value && view.value.screens.length > 1 && current.value ? t('Adicionar widgets em {name}', { name: current.value.screen.name }) : '',
)
const onScreen = (id: string) => current.value?.items.filter((i) => i.widget === id).length ?? 0

async function refresh() {
  if (!screen.value) return
  view.value = await readWidgets()
  if (!view.value.editing) await closeWindow()
}
useArguments<{ screen: string }>(async (next) => {
  screen.value = next.screen
  message.value = undefined
  await refresh()
})
useRefresh(refresh)

async function add(widget: LibraryWidget) {
  const name = { title: t(widget.title) }
  try {
    const [instance, next] = await addWidget({ widget: widget.id, screen: screen.value })
    view.value = next
    message.value = instance ? { text: t('{title} entrou na tela.', name), bad: false } : { text: t('Não há espaço livre para {title} nessa tela.', name), bad: true }
    if (instance && widget.manifest!.options.length) await openWidgetOptions({ instance, screen: screen.value })
  } catch (error) {
    message.value = { text: String(error), bad: true }
  }
}
async function openGallery() {
  await openSettingsAt('gallery')
  await done()
}
async function done() {
  await editWidgets(false)
  await closeWindow()
}
</script>

<template>
  <div class="picker" @keydown.esc="closeWindow">
    <header>
      <h2 v-if="title">{{ title }}</h2>
      <p class="intro">{{ t('Clique num widget para pôr na tela. O painel continua aberto para você adicionar outros.') }}</p>
      <input v-model="query" type="search" :placeholder="t('Buscar')" :aria-label="t('Buscar')" autofocus />
    </header>
    <div class="items">
      <div v-if="view?.loaded && !all.length" class="empty">
        <strong>{{ t('Nenhum widget instalado ainda.') }}</strong>
        <button type="button" @click="openGallery">{{ t('Abrir a Galeria de widgets') }}</button>
      </div>
      <button v-for="widget in shown" :key="widget.id" type="button" :title="t(widget.manifest!.description) || undefined" @click="add(widget)">
        <WidgetPreview :url="widget.preview" />
        <strong>{{ t(widget.title) }}</strong>
        <small>
          {{ widget.manifest!.size.default.w }} × {{ widget.manifest!.size.default.h }}
          <template v-if="onScreen(widget.id)">{{ t('· {n} nesta tela', { n: onScreen(widget.id) }) }}</template>
          <span v-if="widget.manifest!.network" class="icon" role="img" :aria-label="t('Usa a internet')" :title="t('Usa a internet')">&#xe774;</span>
        </small>
      </button>
    </div>
    <footer>
      <span role="status" :class="{ bad: message?.bad }">{{ message?.text }}</span>
      <button type="button" @click="openGallery">{{ t('Galeria…') }}</button>
      <button type="button" class="primary" @click="closeWindow">{{ t('Concluir') }}</button>
    </footer>
  </div>
</template>

<style scoped>
.picker { display: flex; flex-direction: column; height: 100vh; }
header { display: grid; gap: 8px; padding: 14px; border-bottom: 1px solid var(--line); }
.items { flex: 1; overflow-y: auto; display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); align-content: start; gap: 10px; padding: 14px; }
.items > button { display: grid; gap: 6px; justify-items: start; padding: 8px; text-align: left; white-space: normal; }
.items .empty { grid-column: 1 / -1; }
small .icon { font-size: 11px; }
footer { display: flex; align-items: center; gap: 8px; padding: 12px 14px; border-top: 1px solid var(--line); }
footer span { flex: 1; color: var(--dim); font-size: 13px; }
footer .bad { color: var(--bad); }
</style>
