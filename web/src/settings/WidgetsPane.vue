<script setup lang="ts">
// Ajustes › Widgets (WidgetsPane.swift): ícones da mesa e o que está em cada tela. Só a opacidade espera o Salvar.
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { addWidget, editWidgets, readWidgetOptions, readWidgets, removeWidget, setDesktopIcons, setGrid, setWidgetOptions } from './app'
import type { Model } from './model'
import ModalBox from './ModalBox.vue'
import ScreenMap from './ScreenMap.vue'
import SegmentedControl from './SegmentedControl.vue'
import SettingRow from './SettingRow.vue'
import WidgetOptions from './WidgetOptions.vue'
import { CELL, ICON_COLUMNS, ROWS, useRefresh, type PlacedWidget, type ScreenLayer, type Values, type WidgetOptionsView, type WidgetsView } from './widgets'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ go: [pane: string] }>()

const view = ref<WidgetsView>()
const screen = ref('')
const message = ref('')
const options = ref<{ instance: string; view: WidgetOptionsView; error: string }>()

const draft = computed(() => props.model.draft.value!)
const overview = computed(() => props.model.overview.value!)
const profile = computed(() => overview.value.editing)
const isActive = computed(() => profile.value === overview.value.profiles.active)
const current = computed(() => view.value?.screens.find((s) => s.screen.id === screen.value) ?? view.value?.screens[0])
const layer = computed(() => current.value!.layer)
const files = computed(() => (view.value?.library ?? []).filter((w) => w.manifest))
const cell = computed(() => {
  const [low, high] = [layer.value.cellMin ?? CELL.defaults[0], layer.value.cellMax ?? CELL.defaults[1]]
  return { min: Math.min(low, high), max: Math.max(low, high) }
})
const chosenScreen = computed({ get: () => current.value?.screen.id ?? '', set: (id) => (screen.value = id) })

const libraryOf = (item: PlacedWidget) => view.value?.library.find((w) => w.id === item.widget)
const titleOf = (item: PlacedWidget) => item.title ?? t(libraryOf(item)?.title ?? item.widget.replace(/^user:/, ''))
function problemOf(item: PlacedWidget) {
  if (item.missing) return t('Não está mais em {path}', { path: item.shortcut! })
  if (item.shortcut !== undefined) return undefined
  return libraryOf(item) ? libraryOf(item)!.error : t('Arquivo não encontrado (apagado ou renomeado)')
}

async function run(action: () => Promise<WidgetsView | void>) {
  try {
    view.value = (await action()) ?? view.value
    message.value = ''
  } catch (error) {
    message.value = t('Não deu certo: {error}', { error: String(error) })
  }
}
useRefresh(async () => (view.value = await readWidgets(profile.value)))

const place = (instance: string) => ({ instance, screen: current.value!.screen.id, profile: profile.value })
async function openOptions(instance: string) {
  await run(async () => {
    const found = await readWidgetOptions(place(instance))
    options.value = found ? { instance, view: found, error: '' } : undefined
  })
}
async function saveOptions(values: Values) {
  try {
    await setWidgetOptions({ ...place(options.value!.instance), options: values })
    options.value = undefined
  } catch (error) {
    options.value!.error = String(error)
  }
}
async function add(event: Event) {
  const select = event.target as HTMLSelectElement
  const widget = files.value.find((w) => w.id === select.value)
  select.value = ''
  if (!widget) return emit('go', 'gallery')
  let added: string | null = null
  await run(async () => {
    const [instance, next] = await addWidget({ widget: widget.id, screen: current.value!.screen.id, profile: profile.value })
    added = instance
    return next
  })
  if (!added) message.value ||= t('Não há espaço livre para {title} nessa tela.', { title: t(widget.title) })
  else if (widget.manifest!.options.length) await openOptions(added)
}
const grid = (change: Partial<{ [K in keyof ScreenLayer]: ScreenLayer[K] | null }>) =>
  run(() => {
    const { rows, cellMin, cellMax, iconColumns, iconRows } = layer.value
    return setGrid({ screen: current.value!.screen.id, choice: { rows, cellMin, cellMax, iconColumns, iconRows, ...change }, profile: profile.value })
  })
const numberOf = (event: Event) => Number((event.target as HTMLSelectElement).value)
function setCell(side: 'min' | 'max', event: Event) {
  const value = Math.min(CELL.max, Math.max(CELL.min, numberOf(event) || CELL.min))
  const next = side === 'min' ? { cellMin: value, cellMax: Math.max(value, cell.value.max) } : { cellMin: Math.min(value, cell.value.min), cellMax: value }
  void grid(next)
}
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Uma camada por cima da página padrão, em quadros que encaixam na tela. Cada tela tem os seus widgets. Para mudar a posição ou o tamanho, use Editar posições e arraste na própria tela.') }}</p>
    <p v-if="message" class="message" role="alert">{{ message }}</p>

    <section v-if="current">
      <div class="heading">
        <h3>{{ t('Nas telas') }}</h3>
        <SegmentedControl v-if="view!.screens.length > 1" v-model="chosenScreen" :label="t('Tela')" :choices="view!.screens.map((s) => ({ value: s.screen.id, label: s.screen.name }))" />
      </div>
      <div class="card list">
        <small v-if="current.blocked?.why === 'url'">{{ t('Esta tela mostra uma URL: os widgets só aparecem na página padrão.') }}</small>
        <small v-else-if="current.blocked?.why === 'empty'">{{ t('Neste perfil, o DeskWeb não aparece nesta tela.') }}</small>
        <small v-else-if="current.blocked">{{ t('Esta tela usa sempre o perfil “{name}”: os widgets deste perfil não aparecem nela.', { name: current.blocked.name }) }}</small>
        <ScreenMap :grid="current.grid" :items="current.items" :title-of="titleOf" />
        <p v-if="!current.items.length" class="none">{{ t('Nenhum widget nesta tela.') }}</p>
        <div v-for="item in current.items" :key="item.id" class="row">
          <div class="label">
            <span>{{ titleOf(item) }}</span>
            <small v-if="problemOf(item)" class="bad">{{ problemOf(item) }}</small>
            <small v-else>{{ t('{w} × {h} quadros · coluna {x}, linha {y}', { w: item.w, h: item.h, x: item.x + 1, y: item.y + 1 }) }}</small>
          </div>
          <div class="buttons">
            <button v-if="libraryOf(item)?.manifest?.options.length" type="button" :aria-label="`${t('Opções…')} ${titleOf(item)}`" @click="openOptions(item.id)">{{ t('Opções…') }}</button>
            <button type="button" class="icon" :aria-label="`${t('Remover da tela')}: ${titleOf(item)}`" :title="t('Remover da tela')" @click="run(() => removeWidget(place(item.id)))">&#xe74d;</button>
          </div>
        </div>
        <div class="row">
          <select :aria-label="t('Adicionar widget')" @change="add">
            <option value="" selected disabled hidden>+ {{ t('Adicionar widget') }}</option>
            <option v-for="widget in files" :key="widget.id" :value="widget.id">{{ t(widget.title) }}</option>
            <option value="gallery">{{ t('Abrir a Galeria de widgets') }}</option>
          </select>
          <button type="button" :disabled="!view!.enabled || !isActive" :title="isActive ? t('Arraste os widgets na própria tela') : t('Ative este perfil para arrastar os widgets na tela')" @click="run(() => editWidgets(true))">{{ t('Editar posições') }}</button>
        </div>
      </div>

      <div class="card list grid">
        <SettingRow
          for="desktop-icons" :title="t('Mostrar os ícones na mesa')"
          :help="view!.desktopIcons ? t('Ajuste do Windows, vale para todas as telas e perfis.') : t('O Windows não mostra nenhum ícone na mesa (os arquivos continuam na Área de Trabalho) e nenhum quadro fica reservado.')"
        >
          <input id="desktop-icons" type="checkbox" role="switch" :checked="view!.desktopIcons" @change="run(() => setDesktopIcons(($event.target as HTMLInputElement).checked, profile))" />
        </SettingRow>
        <SettingRow :title="t('Espaço para os ícones da mesa')">
          <span class="buttons">
            <select :aria-label="t('Colunas')" :disabled="!view!.desktopIcons" :value="layer.iconColumns" @change="grid({ iconColumns: numberOf($event) })">
              <option :value="0">{{ t('Nenhum') }}</option>
              <option v-for="n in ICON_COLUMNS" :key="n" :value="n">{{ n }} {{ n === 1 ? t('coluna') : t('colunas') }}</option>
            </select>
            <template v-if="layer.iconColumns">
              ×
              <select :aria-label="t('Linhas')" :disabled="!view!.desktopIcons" :value="layer.iconRows ?? 0" @change="grid({ iconRows: numberOf($event) || null })">
                <option v-for="n in current.grid.rows" :key="n" :value="n">{{ n }} {{ n === 1 ? t('linha') : t('linhas') }}</option>
                <option :value="0">{{ t('Altura toda') }}</option>
              </select>
            </template>
          </span>
        </SettingRow>
        <SettingRow for="grid-rows" :title="t('Linhas')">
          <span class="buttons">
            <small>{{ t('{c} × {r} quadros de {w} × {h} px', { c: current.grid.columns, r: current.grid.rows, w: Math.round(current.grid.cellWidth ?? current.grid.cell), h: Math.round(current.grid.cell) }) }}</small>
            <select id="grid-rows" :value="layer.rows ?? 0" @change="grid({ rows: numberOf($event) || null })">
              <option :value="0">{{ t('Automático') }}</option>
              <option v-for="n in ROWS" :key="n" :value="n">{{ n }}</option>
            </select>
          </span>
        </SettingRow>
        <SettingRow :title="t('Tamanho do quadro')" :help="layer.rows ? t('Vale no modo automático de linhas.') : t('A grade ocupa a tela toda, com quadros entre o mínimo e o máximo.')">
          <span class="buttons cell">
            <label v-for="side in (['min', 'max'] as const)" :key="side">
              {{ side === 'min' ? t('Mín.') : t('Máx.') }}
              <input type="number" :min="CELL.min" :max="CELL.max" :step="CELL.step" :value="cell[side]" :disabled="!!layer.rows" @change="setCell(side, $event)" />
              px
            </label>
            <button v-if="layer.cellMin || layer.cellMax" type="button" :disabled="!!layer.rows" @click="grid({ cellMin: null, cellMax: null })">{{ t('Padrão') }}</button>
          </span>
        </SettingRow>
      </div>

      <div class="card list grid">
        <SettingRow for="widget-opacity" :title="t('Opacidade dos widgets')" :help="t('Só os widgets, em todas as telas: a página por trás continua como está. Editando posições, eles aparecem inteiros.')">
          <span class="buttons">
            <input id="widget-opacity" v-model.number="draft.page.widgetOpacity" type="range" min="0.2" max="1" step="0.01" />
            <output for="widget-opacity">{{ Math.round(draft.page.widgetOpacity * 100) }}%</output>
          </span>
        </SettingRow>
      </div>
    </section>
    <p v-else-if="view" class="intro">{{ t('Nenhuma tela conectada.') }}</p>

    <ModalBox v-if="options" bare :title="t(options.view.manifest.name)" @close="options = undefined">
      <WidgetOptions :view="options.view" :error="options.error" @save="saveOptions" @close="options = undefined" @accounts="emit('go', 'accounts')" />
    </ModalBox>
  </div>
</template>

<style scoped>
.heading { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.heading h3 { margin: 0; }
.message, .bad { color: var(--bad); }
.message, .none { margin: 0; }
.none { color: var(--dim); }
.grid { margin-top: 12px; }
.buttons { display: flex; flex: none; align-items: center; gap: 8px; }
.buttons button.icon { font-family: 'Segoe Fluent Icons', 'Segoe MDL2 Assets', sans-serif; font-size: 14px; padding: 7px; }
.cell { gap: 12px; }
.cell input { width: 70px; margin: 0 2px; }
</style>
