<script setup lang="ts">
// Ajustes › Papéis de parede (WallpapersPane.swift): baixar, ver e escolher numa tela só.
import { computed, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { installWallpaper, openPlace, openWallpaperSource, openWallpapersFolder, readWallpapers, refreshWallpapers, removeWallpaper, setWallpaperUpdates, showWallpaperFile, skipWallpaperUpdate, type OptionValues } from './app'
import { groupsOf } from './form'
import { listed } from './gallery'
import ModalBox from './ModalBox.vue'
import type { Model } from './model'
import OptionField from './OptionField.vue'
import SettingRow from './SettingRow.vue'
import ScenePreview from './ScenePreview.vue'
import { badgeOf, CATEGORIES, categoryOf, FILTERS, hasUpdate, isDownloaded, isInstalled, isMine, nameOf, previewOf, summaryOf, type FilterId, type Scene, type SceneEntry, type ScenesView } from './scenes'
import { matches, useRefresh } from './widgets'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ top: [] }>()

const view = ref<ScenesView>()
const detailId = ref<string>()
const filter = ref<FilterId>('all')
const category = ref('')
const query = ref('')
const message = ref('')
const conflict = ref<Scene>()

const page = computed(() => props.model.draft.value!.page)
const items = computed(() => view.value?.items ?? [])
const isActive = (s: Scene) => !!s.use && s.use === props.model.wallpaperId.value
const active = computed(() => items.value.find(isActive))
const detail = computed(() => items.value.find((s) => s.id === detailId.value))
const updates = computed(() => items.value.filter(hasUpdate))
const tabs = computed(() =>
  FILTERS.map((f) => ({ ...f, count: items.value.filter(f.keeps).length })).filter((f, i) => i < 3 || f.count > 0 || f.id === filter.value),
)
const shown = computed(() =>
  items.value.filter((s) => {
    if (!FILTERS.find((f) => f.id === filter.value)!.keeps(s) || (category.value && categoryOf(s) !== category.value)) return false
    return matches(query.value, `${nameOf(s)} ${summaryOf(s)}`)
  }),
)
const byline = computed(() => {
  const { entry, manifest, file } = detail.value!
  if (isMine(detail.value!)) return t('Seu · {file}', { file: file ?? '' })
  const version = entry?.status.version ?? manifest?.version ?? entry?.version ?? ''
  return [t('Versão {version}', { version }), t(CATEGORIES[categoryOf(detail.value!)] ?? ''), entry?.author ?? manifest?.author].filter(Boolean).join(' · ')
})

const options = computed(() => detail.value?.manifest?.options ?? {})
const defaults = computed<OptionValues>(() => Object.fromEntries(Object.entries(options.value).map(([key, def]) => [key, def.default])))
const values = computed<OptionValues>(() => ({ ...defaults.value, ...page.value.wallpaperOptions }))
const followsCity = computed(() => Object.values(options.value).some((def) => def.type === 'city'))
const groups = computed(() => {
  const all = groupsOf(options.value, values.value)
  if (!props.model.draft.value!.followsLocation) return all
  return all.map((g) => ({ ...g, fields: g.fields.filter((f) => f.def.type !== 'city') })).filter((g) => g.fields.length)
})
const location = computed(() => props.model.status.value?.location)
const locationHelp = computed(() => {
  if (!props.model.draft.value!.followsLocation) return t('Desligado, vale a cidade escolhida na busca.')
  if (location.value?.access === 'denied') return t('O Windows negou a Localização ao DeskWeb. Libere em Privacidade e segurança › Localização.')
  if (location.value?.access !== 'granted') return t('Ao salvar, o Windows pode pedir a permissão de Localização.')
  const { place } = location.value
  if (!place) return t('Procurando onde o computador está...')
  return place.city ? t('Agora em {city}. Muda sozinha quando o computador muda de lugar.', { city: place.city }) : t('Lugar encontrado. Muda sozinho quando o computador muda de lugar.')
})

const percent = computed(() => Math.round(page.value.opacity * 100))
const setOpacity = (event: Event) => (page.value.opacity = (event.target as HTMLInputElement).valueAsNumber / 100)

const refresh = async () => (view.value = await readWallpapers())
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
    const read = refreshWallpapers()
    await refresh()
    await read
  })

function open(id?: string) {
  detailId.value = id
  message.value = ''
  emit('top')
}
const use = (s: Scene) => (page.value.wallpaperId = s.use)
const setOption = (key: string, value: unknown) => (page.value.wallpaperOptions = { ...page.value.wallpaperOptions, [key]: value })
const restore = () => delete page.value.wallpaperOptions

async function install(scene: Scene, keepCopy = false) {
  conflict.value = undefined
  const name = nameOf(scene)
  const entry = scene.entry!
  entry.busy = true
  await run(async () => {
    try {
      await installWallpaper(entry.id, keepCopy)
    } catch (error) {
      return t('Não foi possível instalar {name}: {error}', { name, error: String(error) })
    }
    return t('{name} instalado.', { name })
  })
  await props.model.load()
}
/** Arquivo que a pessoa mudou: pergunta antes de gravar por cima. */
const update = (scene: Scene) => (scene.entry!.status.edited ? void (conflict.value = scene) : install(scene))
async function updateAll() {
  for (const scene of updates.value) await update(scene)
}
function skip({ id }: SceneEntry) {
  conflict.value = undefined
  void run(() => skipWallpaperUpdate(id))
}
async function remove(scene: Scene) {
  const { file, use: id, bundled } = scene
  await run(async () => {
    await removeWallpaper(file!)
    if (!bundled && page.value.wallpaperId === id) delete page.value.wallpaperId
    return t('{title} foi para a Lixeira.', { title: nameOf(scene) })
  })
  await props.model.load()
}
const setAutomatic = (event: Event) => run(() => setWallpaperUpdates((event.target as HTMLInputElement).checked))
</script>

<template>
  <div v-if="view && !detail" class="stack">
    <div class="top">
      <p class="intro">{{ t('Baixe, veja e escolha o papel de parede da página padrão. Clique em um para ver a prévia e, no que está em uso, ajustar as opções.') }}</p>
      <button type="button" @click="run(openWallpapersFolder)">{{ t('Abrir pasta') }}</button>
    </div>

    <div v-if="active" class="card in-use">
      <ScenePreview :url="previewOf(active)" />
      <div>
        <span class="badge on">{{ t('Em uso') }}</span>
        <h2>{{ nameOf(active) }}</h2>
        <small>{{ summaryOf(active) }}</small>
        <label class="opacity">
          {{ t('Opacidade') }}
          <input type="range" min="20" max="100" :value="percent" @input="setOpacity" />
          <output>{{ percent }}%</output>
        </label>
      </div>
      <button type="button" class="primary" @click="open(active.id)">{{ t('Configurar…') }}</button>
    </div>

    <div v-if="updates.length" class="card banner">
      <span>{{ t('Atualização disponível na galeria: {names}.', { names: listed(updates.map(nameOf)) }) }}</span>
      <button type="button" class="primary" @click="updateAll">{{ t('Atualizar todos') }}</button>
    </div>
    <p v-if="message" class="intro" role="status">{{ message }}</p>

    <div class="filters">
      <div class="tabs" role="tablist">
        <button v-for="tab in tabs" :key="tab.id" type="button" role="tab" :aria-selected="filter === tab.id" @click="filter = tab.id">{{ t(tab.title) }} {{ tab.count }}</button>
      </div>
      <select v-model="category" :aria-label="t('Categoria')">
        <option value="">{{ t('Todas') }}</option>
        <option v-for="(title, id) in CATEGORIES" :key="id" :value="id">{{ t(title) }}</option>
      </select>
      <input v-model="query" type="search" :placeholder="t('Buscar papel de parede')" :aria-label="t('Buscar papel de parede')" />
    </div>

    <p v-if="!shown.length" class="empty">{{ t('Nenhum papel de parede encontrado.') }}</p>
    <ul class="grid">
      <li v-for="s in shown" :key="s.id" class="card" :class="{ selected: isActive(s) }">
        <button type="button" class="open" :title="t('Ver detalhes')" @click="open(s.id)">
          <ScenePreview :url="previewOf(s)" />
          <strong>{{ nameOf(s) }}</strong>
          <small :class="{ bad: s.error }">{{ summaryOf(s) }}</small>
        </button>
        <div class="actions">
          <span class="badge" :class="badgeOf(s, isActive(s)).kind">{{ t(badgeOf(s, isActive(s)).text) }}</span>
          <span v-if="s.entry?.busy" class="wait">{{ t('Baixando…') }}</span>
          <button v-else-if="isActive(s)" type="button" @click="open(s.id)">{{ t('Configurar…') }}</button>
          <button v-else-if="hasUpdate(s)" type="button" class="primary" @click="update(s)">{{ t('Atualizar') }}</button>
          <button v-else-if="s.use" type="button" @click="use(s)">{{ t('Usar') }}</button>
          <button v-else-if="s.entry && !isInstalled(s)" type="button" class="primary" @click="install(s)">{{ t('Baixar') }}</button>
        </div>
      </li>
    </ul>

    <div class="bottom">
      <button type="button" :disabled="view.loading" @click="reload">{{ t('Atualizar lista') }}</button>
      <label :title="t('Instala a versão nova dos papéis de parede da Galeria assim que ela sai. Os que você editou continuam esperando sua escolha.')">
        <input type="checkbox" :checked="view.automatic" @change="setAutomatic" />
        {{ t('Atualizar instalados sozinho') }}
      </label>
      <small v-if="view.error" class="bad">{{ view.error }}</small>
    </div>
  </div>

  <div v-else-if="detail" class="stack">
    <button type="button" class="back" @click="open()"><span class="icon" aria-hidden="true">&#xE76B;</span>{{ t('Papéis de parede') }}</button>
    <div class="detail">
      <ScenePreview :url="previewOf(detail)" />
      <div class="about">
        <div><span class="badge" :class="badgeOf(detail, isActive(detail)).kind">{{ t(badgeOf(detail, isActive(detail)).text) }}</span></div>
        <h2>{{ nameOf(detail) }}</h2>
        <small>{{ byline }}</small>
        <p :class="{ bad: detail.error }">{{ summaryOf(detail) }}</p>
        <template v-if="detail.entry">
          <p v-if="hasUpdate(detail) && detail.entry.changes" class="card changes">{{ t('Novo na {version}: {changes}', { version: detail.entry.version, changes: detail.entry.changes }) }}</p>
          <small v-if="detail.entry.interactive">{{ t('Responde a cliques no modo interação') }}</small>
          <small v-if="detail.entry.lockScreen">{{ t('Serve para a tela de bloqueio') }}</small>
        </template>
        <div class="buttons">
          <span v-if="detail.entry?.busy">{{ t('Baixando…') }}</span>
          <button v-else-if="detail.entry && !isInstalled(detail)" type="button" class="primary" @click="install(detail)">{{ t('Baixar') }}</button>
          <button v-else-if="hasUpdate(detail)" type="button" class="primary" @click="update(detail)">{{ t('Atualizar para {version}', { version: detail.entry!.version }) }}</button>
          <button v-if="detail.use && !isActive(detail)" type="button" :class="{ primary: !hasUpdate(detail) }" @click="use(detail)">{{ t('Usar') }}</button>
          <button v-if="detail.file" type="button" @click="run(() => showWallpaperFile(detail!.file!))">{{ t('Mostrar no Explorador') }}</button>
          <button v-if="detail.entry" type="button" @click="run(() => openWallpaperSource(detail!.id))">{{ t('Ver código') }}</button>
          <button v-if="isDownloaded(detail)" type="button" @click="remove(detail)">{{ t('Remover') }}</button>
        </div>
      </div>
    </div>
    <p v-if="message" class="intro" role="status">{{ message }}</p>

    <template v-if="isActive(detail)">
      <div class="heading">
        <h2>{{ t('Opções') }}</h2>
        <button type="button" @click="restore">{{ t('Restaurar padrões') }}</button>
      </div>
      <div v-if="followsCity" class="card list">
        <SettingRow :title="t('Usar a localização do computador')" :help="locationHelp" for="follow-location">
          <button v-if="model.draft.value!.followsLocation && location?.access === 'denied'" type="button" @click="openPlace('location')">{{ t('Abrir Configurações do Windows') }}</button>
          <input id="follow-location" v-model="model.draft.value!.followsLocation" type="checkbox" role="switch" />
        </SettingRow>
      </div>
      <section v-for="group in groups" :key="group.name">
        <h3 v-if="group.name">{{ t(group.name) }}</h3>
        <div class="card list">
          <OptionField v-for="f in group.fields" :key="f.key" :def="f.def" :value="values[f.key]" @change="setOption(f.key, $event)" />
        </div>
      </section>
      <section>
        <h3>{{ t('Opacidade') }}</h3>
        <div class="card list">
          <div class="field">
            <label class="row">{{ t('Opacidade') }}<output>{{ percent }}%</output></label>
            <input class="wide" type="range" min="20" max="100" :aria-label="t('Opacidade')" :value="percent" @input="setOpacity" />
            <small>{{ t('Abaixo de 100%, o papel de parede do Windows aparece por trás.') }}</small>
          </div>
        </div>
      </section>
    </template>
    <p v-else class="empty">{{ isInstalled(detail) ? t('As opções aparecem aqui quando este papel de parede estiver em uso. Clique em Usar.') : t('Baixe este papel de parede para usar e ver as opções dele.') }}</p>
  </div>

  <ModalBox v-if="conflict" :title="t('Você mudou o arquivo de {name}', { name: nameOf(conflict) })" @close="conflict = undefined">
    <p>{{ t('A versão {version} da galeria substitui o arquivo .wallpaper.vue. As opções escolhidas no perfil continuam salvas.', { version: conflict.entry!.version }) }}</p>
    <div class="choices">
      <button type="button" class="primary" @click="install(conflict, true)">{{ t('Guardar o meu como cópia e atualizar') }}</button>
      <button type="button" @click="install(conflict)">{{ t('Atualizar e descartar as minhas mudanças') }}</button>
      <button type="button" @click="skip(conflict.entry!)">{{ t('Manter o meu e não avisar desta versão') }}</button>
    </div>
    <template #actions><button type="button" @click="conflict = undefined">{{ t('Cancelar') }}</button></template>
  </ModalBox>
</template>

<style scoped>
.top { display: flex; align-items: flex-start; gap: 12px; }
.top .intro { flex: 1; }
.banner { display: flex; align-items: center; gap: 12px; padding: 10px 14px; border-color: var(--warn); }
.banner span { flex: 1; }
.in-use { display: grid; grid-template-columns: 180px 1fr auto; gap: 16px; align-items: center; padding: 14px; }
.in-use .scene, .detail > .scene { border-radius: 8px; }
.in-use h2, .detail h2 { margin: 6px 0 4px; font-size: 17px; }
.opacity { display: flex; align-items: center; gap: 8px; margin-top: 8px; font-size: 12px; }
.opacity input { width: 170px; }
.filters { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.filters input { flex: 1; min-width: 130px; }
.tabs button { padding: 5px 9px; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 14px; margin: 0; padding: 0; list-style: none; }
.grid li { display: flex; flex-direction: column; overflow: hidden; }
.selected { border-color: var(--accent); }
.open { flex: 1; display: flex; flex-direction: column; gap: 3px; padding: 0 0 4px; border: 0; border-radius: 0; background: none; text-align: left; white-space: normal; }
.open .scene { margin-bottom: 6px; }
.open strong, .open small { padding: 0 12px; }
.open small { display: -webkit-box; overflow: hidden; -webkit-box-orient: vertical; -webkit-line-clamp: 2; }
.actions { display: flex; justify-content: space-between; align-items: center; padding: 8px 12px 12px; }
.detail { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; }
.heading { display: flex; justify-content: space-between; align-items: center; }
.back { align-self: flex-start; display: flex; align-items: center; gap: 6px; }
.back .icon { font-size: 11px; }
.wide { width: 100%; }
.about { display: grid; gap: 8px; align-content: start; }
.about h2, .about p { margin: 0; }
.changes { padding: 8px 12px; border-color: var(--warn); }
.buttons, .bottom { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.bottom { gap: 14px; }
.bottom label { display: flex; align-items: center; gap: 6px; font-size: 13px; }
.choices { display: grid; gap: 8px; }
.bad { color: var(--bad); }
.wait { color: var(--dim); font-size: 12px; }
</style>
