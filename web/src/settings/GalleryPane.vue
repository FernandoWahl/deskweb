<script setup lang="ts">
// Ajustes › Galeria de widgets (GalleryPane.swift): os da galeria e os da pessoa numa grade só. Pôr nas telas fica em Widgets.
import { computed, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { cancelMissingWidgets, chooseWidgetFile, deleteWidget, finishImport, installMissingWidgets, installWidget, openWidgetsFolder, readGallery, refreshGallery, skipWidgetUpdate } from './app'
import { ago, badgeOf, bulkMessage, catalog, FILTERS, GROUPS, hasUpdate, inGroup, isInstalled, listed, nameOf, summaryOf, usesNetwork, type CatalogItem, type FilterId, type GalleryEntry, type GalleryView } from './gallery'
import GalleryDetail from './GalleryDetail.vue'
import ImportWidget from './ImportWidget.vue'
import ModalBox from './ModalBox.vue'
import type { Model } from './model'
import NewWidget from './NewWidget.vue'
import { matches, useRefresh } from './widgets'
import WidgetPreview from './WidgetPreview.vue'

defineProps<{ model: Model }>()
const emit = defineEmits<{ top: []; go: [pane: string] }>()

const view = ref<GalleryView>()
const query = ref('')
const category = ref('')
const filter = ref<FilterId>('all')
const detailId = ref<string>()
const message = ref('')
const creating = ref(false)
const conflict = ref<GalleryEntry>()
const deleting = ref<CatalogItem>()

const items = computed(() => (view.value ? catalog(view.value) : []))
const detail = computed(() => items.value.find((i) => i.id === detailId.value))
const updates = computed(() => items.value.filter(hasUpdate).map((i) => i.entry!))
const missing = computed(() => items.value.filter((i) => !isInstalled(i)).length)
const tabs = computed(() =>
  FILTERS.map((f) => ({ ...f, count: items.value.filter(f.keeps).length })).filter((f, i) => i < 3 || f.count > 0 || f.id === filter.value),
)
const shown = computed(() =>
  items.value.filter((item) => {
    if (!FILTERS.find((f) => f.id === filter.value)!.keeps(item)) return false
    return (!category.value || inGroup(item.entry, category.value)) && matches(query.value, `${nameOf(item)} ${summaryOf(item)}`)
  }),
)

const refresh = async () => (view.value = await readGallery())
useRefresh(refresh)
onMounted(async () => {
  await refresh()
  const { fetched } = view.value!
  if (!fetched || Date.now() - fetched > 10 * 60_000) await reload()
})

async function run(action: () => Promise<string | void>) {
  message.value = ''
  try {
    message.value = (await action()) ?? ''
  } catch (error) {
    message.value = t('Não deu certo: {error}', { error: String(error) })
  }
  await refresh()
}
const reload = () =>
  run(async () => {
    const read = refreshGallery()
    await refresh()
    await read
  })

function open(id?: string) {
  detailId.value = id
  message.value = ''
  emit('top')
}
async function install(entry: GalleryEntry, keepCopy = false) {
  conflict.value = undefined
  const { name, version, status } = entry
  entry.busy = true
  await run(async () => {
    try {
      await installWidget(entry.id, keepCopy)
    } catch (error) {
      return t('Não foi possível instalar {name}: {error}', { name, error: String(error) })
    }
    return status.installed ? t('{name} atualizado para a versão {version}.', { name, version }) : t('{name} instalado. Ponha nas telas em Widgets.', { name })
  })
}
/** Arquivo que a pessoa mudou: pergunta antes de gravar por cima. */
const update = (entry: GalleryEntry) => (entry.status.edited ? void (conflict.value = entry) : install(entry))
async function updateAll() {
  for (const entry of updates.value) await update(entry)
}
function skip(entry: GalleryEntry) {
  conflict.value = undefined
  void run(() => skipWidgetUpdate(entry.id))
}
async function installMissing() {
  const timer = setInterval(() => void refresh(), 400)
  await run(async () => {
    const result = await installMissingWidgets()
    return result ? bulkMessage(result) : undefined
  })
  clearInterval(timer)
}
const finish = (accept: boolean) =>
  run(async () => {
    const file = await finishImport(accept)
    if (!file) return
    filter.value = 'mine'
    detailId.value = undefined
    return t('Importado como {file}.', { file })
  })
function created(file: string) {
  creating.value = false
  void run(async () => t('Criado {file}.', { file }))
}
function remove(item: CatalogItem) {
  deleting.value = undefined
  detailId.value = undefined
  void run(async () => {
    await deleteWidget(item.local!.id)
    return t('{title} foi para a Lixeira.', { title: nameOf(item) })
  })
}
function deletionDetail({ local }: CatalogItem) {
  const { file, screens } = local!
  const rest = screens === 0 ? '' : screens === 1 ? t('Ele está em 1 tela e sai dela.') : t('Ele está em {screens} telas e sai delas.', { screens })
  return `${t('O arquivo {file} vai para a Lixeira (dá para recuperar de lá).', { file })} ${rest}`
}
</script>

<template>
  <div v-if="view" class="stack">
    <GalleryDetail v-if="detail" :item="detail" :message="message" @back="open()" @install="install" @update="update" @remove="deleting = detail" @place="emit('go', 'widgets')" @message="message = $event" />

    <template v-else>
      <div class="top">
        <p class="intro">{{ t('Instale widgets prontos ou crie e importe os seus. Para pôr nas telas, use Widgets. Valem para todos os perfis.') }}</p>
        <button type="button" class="primary" @click="creating = true">{{ t('Novo widget…') }}</button>
        <button type="button" @click="run(chooseWidgetFile)">{{ t('Importar…') }}</button>
        <button type="button" @click="run(openWidgetsFolder)">{{ t('Abrir pasta') }}</button>
        <button type="button" class="icon" :title="t('Guia: como escrever um widget')" :aria-label="t('Guia: como escrever um widget')" @click="emit('go', 'widgetGuide')">&#xe736;</button>
        <button type="button" class="icon" :disabled="view.loading" :title="t('Recarregar a galeria e os seus arquivos')" :aria-label="t('Recarregar a galeria e os seus arquivos')" @click="reload">&#xe72c;</button>
      </div>

      <div v-if="updates.length" class="card banner warn">
        <span>{{ updates.length === 1 ? t('1 widget instalado tem versão nova: {names}.', { names: updates[0]!.name }) : t('{n} widgets instalados têm versão nova: {names}.', { n: updates.length, names: listed(updates.map((e) => e.name)) }) }}</span>
        <button type="button" class="primary" @click="updateAll">{{ t('Atualizar todos') }}</button>
      </div>
      <div v-if="view.bulk" class="card banner">
        <span id="bulk">{{ t('Baixando widgets: {done} de {total}', { done: view.bulk.done, total: view.bulk.total }) }}</span>
        <progress :value="view.bulk.done" :max="Math.max(view.bulk.total, 1)" aria-labelledby="bulk" />
        <button type="button" :disabled="view.bulk.cancelled" @click="cancelMissingWidgets">{{ t('Cancelar') }}</button>
      </div>
      <div v-else-if="missing" class="card banner">
        <span>{{ missing === 1 ? t('1 widget da galeria ainda não está neste computador.') : t('{n} widgets da galeria ainda não estão neste computador.', { n: missing }) }}</span>
        <button type="button" :title="t('Baixa os widgets que faltam. Nenhum vai para as telas sozinho.')" @click="installMissing">{{ t('Baixar todos') }}</button>
      </div>
      <p v-if="message" class="intro" role="status">{{ message }}</p>

      <div class="filters">
        <div class="tabs" role="tablist">
          <button v-for="tab in tabs" :key="tab.id" type="button" role="tab" :aria-selected="filter === tab.id" @click="filter = tab.id">{{ t(tab.title) }} {{ tab.count }}</button>
        </div>
        <select v-model="category" :aria-label="t('Categoria')">
          <option value="">{{ t('Todas') }}</option>
          <option v-for="(title, id) in GROUPS" :key="id" :value="id">{{ id.includes('.') ? '\u00a0\u00a0\u00a0\u00a0' : '' }}{{ t(title) }}</option>
        </select>
        <input v-model="query" type="search" :placeholder="t('Buscar widget')" :aria-label="t('Buscar widget')" />
      </div>

      <p v-if="!items.length" class="empty">{{ view.loading ? t('Buscando a galeria…') : t('A galeria não carregou. Veja a conexão e tente de novo.') }}</p>
      <p v-else-if="!shown.length" class="empty">{{ t('Nenhum widget com esse filtro.') }}</p>
      <ul class="grid">
        <li v-for="item in shown" :key="item.id" class="card">
          <button type="button" class="open" :title="t('Ver detalhes')" @click="open(item.id)">
            <WidgetPreview :url="item.entry?.preview" :height="120" />
            <strong>{{ nameOf(item) }}</strong>
            <small :class="{ bad: item.local?.error }">{{ summaryOf(item) }}</small>
          </button>
          <div class="actions">
            <span class="badge" :class="badgeOf(item).kind">{{ t(badgeOf(item).text) }}</span>
            <span v-if="usesNetwork(item)" class="icon net" role="img" :title="t('Usa a internet')" :aria-label="t('Usa a internet')">&#xe774;</span>
            <template v-if="item.entry">
              <span v-if="item.entry.busy" class="wait">{{ t('Baixando…') }}</span>
              <button v-else-if="hasUpdate(item)" type="button" class="primary" @click="update(item.entry)">{{ t('Atualizar') }}</button>
              <button v-else-if="!isInstalled(item)" type="button" :aria-label="`${t('Instalar')} ${nameOf(item)}`" @click="install(item.entry)">{{ t('Instalar') }}</button>
            </template>
          </div>
        </li>
      </ul>

      <small>
        {{ t('Seus widgets ficam em {folder}. Arraste um .widget.vue para esta janela para importar. Ao salvar um arquivo, os widgets nas telas se atualizam sozinhos.', { folder: view.folder }) }}
        <span v-if="view.error" class="line bad">{{ t('Não foi possível atualizar a lista: {error}', { error: view.error }) }}</span>
        <span v-else-if="view.fetched" class="line">{{ t('Da pasta gallery do repositório {repository} · atualizada {when}', { repository: 'FernandoWahl/deskweb', when: ago(view.fetched) }) }}</span>
      </small>
    </template>

    <NewWidget v-if="creating" @close="creating = false" @created="created" />
    <ImportWidget v-if="view.import" :preview="view.import" @finish="finish" />
    <ModalBox v-if="conflict" :title="t('Você mudou o arquivo do widget {name}', { name: conflict.name })" @close="conflict = undefined">
      <p>{{ t('A versão {version} da galeria substitui o arquivo, e as suas mudanças se perdem. As telas que usam o widget continuam com ele, no mesmo lugar e com as mesmas opções.', { version: conflict.version }) }}</p>
      <div class="choices">
        <button type="button" class="primary" @click="install(conflict, true)">{{ t('Guardar a minha como cópia e atualizar') }}</button>
        <button type="button" @click="install(conflict)">{{ t('Atualizar e descartar as minhas mudanças') }}</button>
        <button type="button" @click="skip(conflict)">{{ t('Manter a minha e não avisar desta versão') }}</button>
      </div>
      <template #actions><button type="button" @click="conflict = undefined">{{ t('Cancelar') }}</button></template>
    </ModalBox>
    <ModalBox v-if="deleting" :title="t('Apagar “{name}”?', { name: nameOf(deleting) })" @close="deleting = undefined">
      <p>{{ deletionDetail(deleting) }}</p>
      <template #actions>
        <button type="button" autofocus @click="deleting = undefined">{{ t('Cancelar') }}</button>
        <button type="button" class="danger" @click="remove(deleting)">{{ t('Apagar') }}</button>
      </template>
    </ModalBox>
  </div>
</template>

<style scoped>
.top { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.top .intro { flex: 1 1 100%; }
.top .icon { padding: 7px 9px; font-family: 'Segoe Fluent Icons', 'Segoe MDL2 Assets', sans-serif; font-size: 14px; }
.banner { display: flex; align-items: center; gap: 12px; padding: 10px 14px; }
.banner span { flex: 1; }
.banner.warn { border-color: var(--warn); }
progress { flex: 1; accent-color: var(--accent); }
.filters { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.filters input { flex: 1; min-width: 130px; }
.tabs button { padding: 5px 9px; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(180px, 1fr)); gap: 12px; margin: 0; padding: 0; list-style: none; }
.grid li { display: flex; flex-direction: column; overflow: hidden; }
.open { flex: 1; display: flex; flex-direction: column; gap: 3px; padding: 0 0 4px; border: 0; border-radius: 0; background: none; text-align: left; white-space: normal; }
.open strong { margin-top: 6px; }
.open strong, .open small { padding: 0 12px; }
.open small { display: -webkit-box; min-height: 2.8em; overflow: hidden; -webkit-box-orient: vertical; -webkit-line-clamp: 2; }
.open small.bad, .bad { color: var(--bad); }
.actions { display: flex; align-items: center; gap: 6px; min-height: 48px; padding: 6px 12px 10px; }
.actions button, .wait { margin-left: auto; }
.wait, .net { color: var(--dim); font-size: 12px; }
.line { display: block; margin-top: 4px; }
.choices { display: grid; gap: 8px; }
</style>
