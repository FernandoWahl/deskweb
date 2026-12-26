<script setup lang="ts">
// Opção de fotos e vídeos (MediaField.swift): arrastar arquivos ou pastas, ver as miniaturas e tirar da lista.
import { computed, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { t } from '../i18n/messages'
import { chooseMedia, readMedia, type MediaItem } from './app'

const props = defineProps<{ label: string; paths: string[] }>()
const emit = defineEmits<{ change: [paths: string[]] }>()

const items = ref<MediaItem[]>([])
const durations = reactive<Record<string, string>>({})
const error = ref('')
const folders = computed(() => items.value.filter((i) => i.folder))
const files = computed(() => items.value.filter((i) => !i.folder))

watch(
  () => props.paths,
  async (paths) => {
    try {
      const read = await readMedia(paths)
      if (paths === props.paths) items.value = read // a lista pode ter mudado enquanto lia
    } catch (reason) {
      error.value = String(reason)
    }
  },
  { immediate: true },
)

function add(paths: string[]) {
  const fresh = paths.filter((path) => !props.paths.includes(path))
  if (fresh.length) emit('change', [...props.paths, ...fresh])
}
const remove = (path: string) => emit('change', props.paths.filter((p) => p !== path))

async function choose(folder: boolean) {
  error.value = ''
  try {
    add(await chooseMedia(folder))
  } catch (reason) {
    error.value = String(reason)
  }
}

function showDuration(path: string, event: Event) {
  const seconds = Math.floor((event.target as HTMLVideoElement).duration)
  if (Number.isFinite(seconds)) durations[path] = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`
}

// Quem recebe os arquivos soltos na janela é o app (settings_window.rs).
const dropped = (event: Event) => add((event as CustomEvent<string[]>).detail)
onMounted(() => window.addEventListener('deskweb:media', dropped))
onBeforeUnmount(() => window.removeEventListener('deskweb:media', dropped))
</script>

<template>
  <div class="media">
    <div class="row">
      <span>{{ t(label) }}</span>
      <span class="buttons">
        <button type="button" @click="choose(false)">{{ t('Adicionar arquivos…') }}</button>
        <button type="button" @click="choose(true)">{{ t('Adicionar pasta…') }}</button>
      </span>
    </div>
    <div v-for="folder in folders" :key="folder.path" class="row" :title="folder.path">
      <span>
        {{ folder.name }} · {{ folder.count }}<br />
        <small>{{ t('O que entrar nesta pasta aparece aqui sozinho.') }}</small>
      </span>
      <button type="button" @click="remove(folder.path)">{{ t('Deixar de acompanhar') }}</button>
    </div>
    <ul v-if="files.length">
      <li v-for="file in files" :key="file.path" :title="file.path">
        <span v-if="file.missing" class="missing">{{ t('Não encontrado') }}</span>
        <video v-else-if="file.video" :src="file.url" muted preload="metadata" @loadedmetadata="showDuration(file.path, $event)" />
        <img v-else :src="file.url" alt="" loading="lazy" decoding="async" />
        <span v-if="durations[file.path]" class="time">{{ durations[file.path] }}</span>
        <button type="button" :aria-label="t('Tirar {name} da lista', { name: file.name })" @click="remove(file.path)">
          <span class="icon" aria-hidden="true">&#xE711;</span>
        </button>
      </li>
    </ul>
    <div class="drop" :class="{ empty: !paths.length }">
      {{ t('Arraste fotos, vídeos ou uma pasta para cá') }}
      <small>JPG, PNG, WebP, GIF · MP4, WebM</small>
    </div>
    <small v-if="error" class="bad" role="alert">{{ error }}</small>
  </div>
</template>

<style scoped>
.media { display: grid; gap: 12px; }
.buttons { display: flex; gap: 8px; }
ul { display: grid; grid-template-columns: repeat(auto-fill, minmax(112px, 1fr)); gap: 8px; max-height: 250px; margin: 0; padding: 0; overflow-y: auto; list-style: none; }
li { position: relative; aspect-ratio: 16 / 10; overflow: hidden; border-radius: 6px; background: var(--hover); }
img, video { width: 100%; height: 100%; object-fit: cover; }
.missing { display: grid; height: 100%; place-items: center; color: var(--dim); font-size: 12px; }
.time { position: absolute; bottom: 5px; left: 5px; padding: 1px 6px; border-radius: 9px; background: rgb(0 0 0 / 0.65); color: #fff; font-size: 11px; font-variant-numeric: tabular-nums; }
li button { position: absolute; top: 4px; right: 4px; display: grid; width: 24px; min-width: 0; height: 24px; min-height: 0; padding: 0; place-items: center; border: 0; border-radius: 50%; background: rgb(0 0 0 / 0.65); color: #fff; }
.bad { color: var(--bad); }
li .icon { font-size: 10px; }
.drop { display: grid; gap: 4px; place-content: center; min-height: 60px; padding: 8px; border: 1.5px dashed var(--line); border-radius: 8px; text-align: center; }
.drop.empty { min-height: 130px; }
:global(body.dropping-media) .drop { border-color: var(--accent); background: var(--hover); }
</style>
