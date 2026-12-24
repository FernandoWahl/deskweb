<script setup lang="ts">
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import type { OptionValues, Wallpaper } from './app'
import { groupsOf } from './form'
import type { Model } from './model'
import OptionField from './OptionField.vue'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ top: [] }>()

const CATEGORIES: Record<string, string> = { sky: 'Céu ao vivo', clock: 'Relógios', system: 'Painéis', ambient: 'Ambiente' }

const detailId = ref<string | null>(null)
const category = ref('')
const query = ref('')

const page = computed(() => props.model.draft.value!.page)
const wallpapers = computed(() => props.model.overview.value!.wallpapers)
const find = (id?: string | null) => wallpapers.value.find((w) => w.id === id)
const active = computed(() => find(props.model.wallpaperId.value))
const detail = computed(() => find(detailId.value))
const isActive = (w: Wallpaper) => w.id === active.value?.id

const plain = (text: string) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase()
const shown = computed(() =>
  wallpapers.value.filter(({ manifest: m }) => {
    if (category.value && m.category !== category.value) return false
    return plain(`${t(m.name)} ${t(m.description)}`).includes(plain(query.value.trim()))
  }),
)

const defaults = (w: Wallpaper): OptionValues =>
  Object.fromEntries(Object.entries(w.manifest.options).map(([key, def]) => [key, def.default]))
const values = computed<OptionValues>(() => (detail.value ? { ...defaults(detail.value), ...page.value.wallpaperOptions } : {}))
const groups = computed(() => (detail.value ? groupsOf(detail.value.manifest.options, values.value) : []))

const percent = computed(() => Math.round(page.value.opacity * 100))
const setOpacity = (event: Event) => (page.value.opacity = (event.target as HTMLInputElement).valueAsNumber / 100)

function open(id: string | null) {
  detailId.value = id
  emit('top')
}
const use = (w: Wallpaper) => (page.value.wallpaperId = w.id)
const setOption = (key: string, value: unknown) => (page.value.wallpaperOptions = { ...page.value.wallpaperOptions, [key]: value })
const restore = () => delete page.value.wallpaperOptions
</script>

<template>
  <div v-if="!detail" class="stack">
    <p class="intro">{{ t('Veja e escolha o papel de parede da área de trabalho. Clique em um para ver a prévia e, no que está em uso, ajustar as opções.') }}</p>

    <div v-if="active" class="card in-use">
      <img :src="`previews/${active.id}.png`" alt="" />
      <div>
        <span class="badge on">{{ t('Em uso') }}</span>
        <h2>{{ t(active.manifest.name) }}</h2>
        <small>{{ t(active.manifest.description) }}</small>
        <label class="opacity">
          {{ t('Opacidade') }}
          <input type="range" min="20" max="100" :value="percent" @input="setOpacity" />
          <output>{{ percent }}%</output>
        </label>
      </div>
      <button type="button" class="primary" @click="open(active.id)">{{ t('Configurar…') }}</button>
    </div>

    <div class="filters">
      <label>
        {{ t('Categoria') }}
        <select v-model="category">
          <option value="">{{ t('Todas') }}</option>
          <option v-for="(title, id) in CATEGORIES" :key="id" :value="id">{{ t(title) }}</option>
        </select>
      </label>
      <input v-model="query" type="search" :placeholder="t('Buscar papel de parede')" :aria-label="t('Buscar papel de parede')" />
    </div>

    <p v-if="!shown.length" class="empty">{{ t('Nenhum papel de parede encontrado.') }}</p>
    <ul class="grid">
      <li v-for="w in shown" :key="w.id" class="card" :class="{ selected: isActive(w) }">
        <button type="button" class="open" :title="t('Ver detalhes')" @click="open(w.id)">
          <img :src="`previews/${w.id}.png`" alt="" />
          <strong>{{ t(w.manifest.name) }}</strong>
          <small>{{ t(w.manifest.description) }}</small>
        </button>
        <div class="actions">
          <span class="badge" :class="{ on: isActive(w) }">{{ isActive(w) ? t('Em uso') : t('Instalado') }}</span>
          <button v-if="isActive(w)" type="button" @click="open(w.id)">{{ t('Configurar…') }}</button>
          <button v-else type="button" @click="use(w)">{{ t('Usar') }}</button>
        </div>
      </li>
    </ul>
  </div>

  <div v-else class="stack">
    <button type="button" class="back" @click="open(null)"><span class="icon" aria-hidden="true">&#xE76B;</span>{{ t('Papéis de parede') }}</button>
    <div class="detail">
      <img :src="`previews/${detail.id}.png`" alt="" />
      <div>
        <span class="badge" :class="{ on: isActive(detail) }">{{ isActive(detail) ? t('Em uso') : t('Instalado') }}</span>
        <h2>{{ t(detail.manifest.name) }}</h2>
        <small>{{ t('Versão {version}', { version: detail.manifest.version }) }} · {{ t(CATEGORIES[detail.manifest.category] ?? '') }}<template v-if="detail.manifest.author"> · {{ detail.manifest.author }}</template></small>
        <p>{{ t(detail.manifest.description) }}</p>
        <button v-if="!isActive(detail)" type="button" class="primary" @click="use(detail)">{{ t('Usar') }}</button>
      </div>
    </div>

    <template v-if="isActive(detail)">
      <div class="heading">
        <h2>{{ t('Opções') }}</h2>
        <button type="button" @click="restore">{{ t('Restaurar padrões') }}</button>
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
    <p v-else class="empty">{{ t('As opções aparecem aqui quando este papel de parede estiver em uso. Clique em Usar.') }}</p>
  </div>
</template>

<style scoped>
img { display: block; width: 100%; aspect-ratio: 16 / 10; object-fit: cover; }
.in-use { display: grid; grid-template-columns: 180px 1fr auto; gap: 16px; align-items: center; padding: 14px; }
.in-use img, .detail img { border-radius: 8px; }
.in-use h2, .detail h2 { margin: 6px 0 4px; font-size: 17px; }
.opacity { display: flex; align-items: center; gap: 8px; margin-top: 8px; font-size: 12px; }
.opacity input { width: 170px; }
.filters { display: flex; justify-content: space-between; align-items: center; gap: 12px; }
.filters input { width: 220px; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 14px; margin: 0; padding: 0; list-style: none; }
.grid li { display: flex; flex-direction: column; overflow: hidden; }
.selected { border-color: var(--accent); }
.open { flex: 1; display: flex; flex-direction: column; gap: 3px; padding: 0 0 4px; border: 0; border-radius: 0; background: none; text-align: left; }
.open img { margin-bottom: 6px; }
.open strong, .open small { padding: 0 12px; }
.open small { display: -webkit-box; overflow: hidden; -webkit-box-orient: vertical; -webkit-line-clamp: 2; }
.actions { display: flex; justify-content: space-between; align-items: center; padding: 8px 12px 12px; }
.detail { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; }
.heading { display: flex; justify-content: space-between; align-items: center; }
.back { align-self: flex-start; display: flex; align-items: center; gap: 6px; }
.back .icon { font-size: 11px; }
.wide { width: 100%; }
</style>
