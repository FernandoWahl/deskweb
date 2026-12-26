<wallpaper>
{
  "name": "Fotos e vídeos",
  "description": "Suas fotos e seus vídeos como fundo, trocando de tempos em tempos.",
  "category": "ambient",
  "version": "1.0",
  "icon": "photo.stack",
  "author": "DeskWeb",
  "github": "FernandoWahl",
  "network": false,
  "interactive": false,
  "capabilities": ["media"],
  "options": {
    "arquivos": {
      "type": "media",
      "label": "Fotos e vídeos",
      "help": "Os arquivos ficam onde estão, sem cópia. Os vídeos tocam sempre sem som."
    },
    "encaixe": {
      "type": "select",
      "label": "Encaixe",
      "default": "preencher",
      "choices": [
        { "value": "preencher", "label": "Preencher a tela" },
        { "value": "inteira", "label": "Imagem inteira" }
      ]
    },
    "intervalo": {
      "type": "select",
      "label": "Trocar a cada",
      "default": "30",
      "choices": [
        { "value": "5", "label": "5 minutos" },
        { "value": "30", "label": "30 minutos" },
        { "value": "60", "label": "1 hora" },
        { "value": "1440", "label": "1 dia" },
        { "value": "abrir", "label": "Vez que o DeskWeb abrir" },
        { "value": "nunca", "label": "Nunca" }
      ]
    },
    "ordem": {
      "type": "select",
      "label": "Ordem",
      "default": "sorteada",
      "choices": [
        { "value": "sorteada", "label": "Sorteada" },
        { "value": "lista", "label": "Da lista" }
      ]
    },
    "telas": {
      "type": "toggle",
      "label": "Uma diferente em cada tela",
      "default": true
    }
  }
}
</wallpaper>

<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { t } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  context: { type: Object, default: null },
  reducedMotion: { type: Boolean, default: false },
})

const MINUTE = 60_000
const VIDEO = /\.(mp4|m4v|mov|webm)$/i
const opened = Math.floor(performance.timeOrigin / MINUTE)

const now = ref(Date.now())
const failed = ref(new Set())
const video = ref(null)

const chosen = computed(() => (Array.isArray(props.options.arquivos) ? props.options.arquivos : []))
const files = computed(() => chosen.value.filter((url) => !failed.value.has(url)))

// A vez sai do relógio, não de um contador: todas as telas concordam e reabrir o app não recomeça a lista.
const turn = computed(() => {
  const every = props.options.intervalo
  if (every === 'nunca') return 0
  if (every === 'abrir') return opened
  const local = now.value - new Date(now.value).getTimezoneOffset() * MINUTE
  return Math.floor(local / (Number(every) * MINUTE)) || 0
})

/** Embaralha sempre igual para a mesma volta da lista. */
function shuffled(list, seed) {
  const out = [...list]
  let state = (seed + 1) * 2654435761
  for (let i = out.length - 1; i > 0; i--) {
    state = (Math.imul(state ^ (state >>> 15), 2246822519) + 1013904223) >>> 0
    const j = state % (i + 1)
    ;[out[i], out[j]] = [out[j], out[i]]
  }
  return out
}

const current = computed(() => {
  const count = files.value.length
  if (!count) return null
  const lap = Math.floor(turn.value / count)
  const list = props.options.ordem === 'lista' ? files.value : shuffled(files.value, lap)
  const screen = props.options.telas === false ? 0 : Math.max(0, (props.context?.screen?.index ?? 1) - 1)
  return list[(turn.value + screen) % count]
})
const isVideo = computed(() => VIDEO.test((current.value ?? '').split('?')[0]))

function skip(url) {
  failed.value = new Set([...failed.value, url])
}
// Mudou a lista: um arquivo que não abriu pode ter voltado.
watch(() => chosen.value.join('\n'), () => (failed.value = new Set()))

// `requestAnimationFrame` espera a página voltar da pausa, então nada troca com a mesa coberta.
let frame = 0
const timer = setInterval(() => {
  cancelAnimationFrame(frame)
  frame = requestAnimationFrame(() => (now.value = Date.now()))
}, MINUTE / 4)
onBeforeUnmount(() => {
  clearInterval(timer)
  cancelAnimationFrame(frame)
})

// Movimento reduzido (ou bateria, conforme Ajustes › Energia): o vídeo fica parado no primeiro quadro.
watch(
  [video, () => props.reducedMotion],
  ([element, still]) => {
    if (!element) return
    if (still) element.pause()
    else element.play()?.catch(() => {}) // recusado quando a página já trocou de arquivo
  },
  { flush: 'post' },
)
</script>

<template>
  <main class="stage" :class="{ whole: options.encaixe === 'inteira' }">
    <Transition name="fade">
      <video v-if="current && isVideo" :key="current" ref="video" class="media" :src="current" muted loop playsinline preload="auto" @error="skip(current)" />
      <img v-else-if="current" :key="current" class="media" :src="current" alt="" @error="skip(current)" />
    </Transition>
    <div v-if="!current" class="empty">
      <strong>{{ chosen.length ? t('Nenhum destes arquivos abriu') : t('Escolha suas fotos e seus vídeos') }}</strong>
      <span>{{ t('Em Ajustes › Papéis de parede › Fotos e vídeos.') }}</span>
    </div>
  </main>
</template>

<style scoped>
.stage { position: relative; width: 100%; height: 100%; overflow: hidden; background: #000; }
.media { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; }
.whole .media { object-fit: contain; }
.fade-enter-active, .fade-leave-active { transition: opacity 1.2s ease; }
.fade-enter-from, .fade-leave-to { opacity: 0; }
.empty { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; background: #14161c; color: #f4f4f5; font-family: Inter, system-ui, sans-serif; text-align: center; }
.empty strong { font-size: 24px; font-weight: 400; }
.empty span { color: #a9adb8; font-size: 15px; }
@media (prefers-reduced-motion: reduce) { .fade-enter-active, .fade-leave-active { transition: none; } }
</style>
