<script setup lang="ts">
// Lab: abre qualquer papel de parede ou widget da Galeria no navegador, compilado na hora com o
// compilador do app, com as opções do manifesto num painel e dados falsos do Mac (mock).
// Atalhos: H esconde/mostra o painel, [ e ] vão para o item anterior/seguinte.
import { computed, onBeforeUnmount, onMounted, reactive, ref, shallowRef, watch, watchEffect } from 'vue'
import { createDeskweb } from '../deskweb/useDeskweb'
import { installMock } from '../deskweb/mock'
import type { WidgetOptionValue } from '../deskweb/types'
import { fmt } from '../i18n/format'
import WallpaperHost from '../wallpapers/WallpaperHost.vue'
import { instantiateWallpaper, type WallpaperDefinition, type WallpaperProps } from '../wallpapers/runtime'
import WidgetHost from '../widgets/WidgetHost.vue'
import { widgetFor, type WidgetProps } from '../widgets/registry'
import { compileEntry, groupOptions, initialValues, isVisible, type LabCompiled, type LabEntry, type LabKind } from './catalog'
import { wallpaperEntries, widgetEntries } from './sources'
import SkyDebugMenu from '../sky/SkyDebugMenu.vue'
import type { RareEventId } from '../sky/debug'
import { labModules, skyLandscape, skyRareEvent, skySearch } from './skyOverride'
import { REDUCE_MOTION_CLASS } from '../sky/recurring'
import { CLIMATES, CLIMATE_TITLES } from '../sky/weather'
import { compareSearch, frameSrc } from './compare'

const DEFAULT_LOCATION = { lat: -23.55, lon: -46.63, city: 'São Paulo' }

// ---- Ponte falsa do app (dados do Mac que mudam a cada 2 s) ----
const startParams = new URLSearchParams(location.search)
const alert = ref(startParams.get('demo') === 'alert')
/** Música tocando no Mac (o player responde aos controles dos widgets) e agentes de IA na mesa. */
const music = ref(startParams.get('music') === '1')
const agents = ref(startParams.get('agents') === '1')
let stopMock = installMock(window, 2000, alert.value, { music: music.value, agents: agents.value })
const desk = createDeskweb(window)
watch([alert, music, agents], ([a, m, g]) => {
  stopMock()
  stopMock = installMock(window, 2000, a, { music: m, agents: g })
  window.dispatchEvent(new CustomEvent('deskweb:system', { detail: window.deskweb!.system }))
  window.dispatchEvent(new CustomEvent('deskweb:change', { detail: window.deskweb! }))
})
onBeforeUnmount(() => {
  stopMock()
  desk.stop()
})

// ---- Seleção (fica na URL para sobreviver ao recarregar quando um arquivo é salvo) ----
const params = new URLSearchParams(location.search)
const tab = ref<LabKind>(params.get('tab') === 'widget' ? 'widget' : 'wallpaper')
const wallpaperId = ref(params.get('wallpaper') ?? wallpaperEntries[0]?.id ?? '')
const widgetId = ref(params.get('widget') ?? widgetEntries[0]?.id ?? '')
const query = ref('')
/** id do campo de uma opção, para o rótulo apontar para ele (`<label for>`). */
const fieldId = (key: string) => `lab-opt-${key}`
/** Um lado da comparação (iframe): sem painel, recebe os efeitos pedidos pelo Lab de fora. */
const embedded = params.get('embed') === '1'
const panelOpen = ref(!embedded)
const reducedMotion = ref(false)
/** Simula "Durante reuniões › Menos movimento" (o app manda `calm` no contexto). */
const meetingCalm = ref(false)
watch(meetingCalm, (on) => {
  const api = window.deskweb
  if (!api) return
  api.calm = on
  window.dispatchEvent(new CustomEvent('deskweb:change', { detail: api }))
})
const plainBackground = ref(params.get('bg') === 'plain')
// Como a foto da tela de bloqueio sai: opções de `lockScreen` do manifesto, movimento reduzido e sem widgets.
const lockScreen = ref(params.get('lock') === '1')
// Query do menu "Debug da Cena" (hora, velocidade, clima, lua...), guardada em ?sky= na URL do Lab.
skySearch.value = params.get('sky') ?? ''
let rareSeq = 0
function triggerRare(kind: RareEventId) {
  // Comparando, o evento vai para os dois lados (cada um é um Lab num iframe).
  if (comparing.value) {
    for (const frame of document.querySelectorAll<HTMLIFrameElement>('.compare iframe')) {
      frame.contentWindow?.postMessage({ type: 'lab-rare', kind }, location.origin)
    }
    return
  }
  skyRareEvent.value = { seq: ++rareSeq, kind }
}
function onMessage(event: MessageEvent) {
  if (event.origin !== location.origin || event.data?.type !== 'lab-rare') return
  skyRareEvent.value = { seq: ++rareSeq, kind: event.data.kind as RareEventId }
}
onMounted(() => window.addEventListener('message', onMessage))
onBeforeUnmount(() => window.removeEventListener('message', onMessage))

// ---- Comparar: o papel de parede em duas metades, o lado B com outro clima e/ou outra hora ----
const comparing = ref(params.get('cmp') === '1' && !embedded)
const compareClimate = ref(params.get('cmpWeather') ?? 'storm')
const compareTime = ref(params.get('cmpAt') ?? '')
const climateChoices = CLIMATES.map((id) => ({ id, label: CLIMATE_TITLES[id] }))
const frames = computed(() => {
  // As duas metades simulam o mesmo Mac (carga, música e agentes).
  const base = `?tab=wallpaper&wallpaper=${encodeURIComponent(wallpaperId.value)}${alert.value ? '&demo=alert' : ''}${music.value ? '&music=1' : ''}${agents.value ? '&agents=1' : ''}`
  return {
    a: frameSrc(base, skySearch.value),
    b: frameSrc(base, compareSearch(skySearch.value, { climate: compareClimate.value, time: compareTime.value })),
  }
})

// ---- Gravar: um vídeo curto da aba (o Chrome pergunta o que compartilhar; escolha esta aba) ----
const recording = ref(0)
const recordError = ref('')
async function record(seconds = 10) {
  recordError.value = ''
  let stream: MediaStream
  try {
    stream = await navigator.mediaDevices.getDisplayMedia({
      video: { frameRate: 30 },
      audio: false,
      preferCurrentTab: true,
      selfBrowserSurface: 'include',
    } as DisplayMediaStreamOptions)
  } catch (error) {
    recordError.value = error instanceof Error ? error.message : String(error)
    return
  }
  const type = ['video/webm;codecs=vp9', 'video/webm'].find((t) => MediaRecorder.isTypeSupported(t)) ?? ''
  const recorder = new MediaRecorder(stream, type ? { mimeType: type, videoBitsPerSecond: 8_000_000 } : undefined)
  const chunks: Blob[] = []
  recorder.ondataavailable = (e) => e.data.size && chunks.push(e.data)
  recorder.onstop = () => {
    stream.getTracks().forEach((t) => t.stop())
    const link = document.createElement('a')
    link.href = URL.createObjectURL(new Blob(chunks, { type: 'video/webm' }))
    link.download = `deskweb-lab-${selectedId.value}-${new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-')}.webm`
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 10_000)
    panelOpen.value = true
    recording.value = 0
  }
  panelOpen.value = false // o vídeo sai sem o painel
  recording.value = seconds
  recorder.start()
  const tick = window.setInterval(() => {
    recording.value--
    if (recording.value <= 0) {
      window.clearInterval(tick)
      if (recorder.state !== 'inactive') recorder.stop()
    }
  }, 1000)
}

watch([tab, wallpaperId, widgetId, alert, music, agents, plainBackground, skySearch, lockScreen, comparing, compareClimate, compareTime], () => {
  if (embedded) return
  const next = new URLSearchParams()
  next.set('tab', tab.value)
  if (wallpaperId.value) next.set('wallpaper', wallpaperId.value)
  if (widgetId.value) next.set('widget', widgetId.value)
  if (alert.value) next.set('demo', 'alert')
  if (music.value) next.set('music', '1')
  if (agents.value) next.set('agents', '1')
  if (plainBackground.value) next.set('bg', 'plain')
  if (skySearch.value) next.set('sky', skySearch.value)
  if (lockScreen.value) next.set('lock', '1')
  if (comparing.value) {
    next.set('cmp', '1')
    if (compareClimate.value) next.set('cmpWeather', compareClimate.value)
    if (compareTime.value) next.set('cmpAt', compareTime.value)
  }
  history.replaceState(null, '', `${location.pathname}?${next}`)
})

const entries = computed(() => (tab.value === 'wallpaper' ? wallpaperEntries : widgetEntries))
const filtered = computed(() => {
  const q = query.value.trim().toLowerCase()
  if (!q) return entries.value
  return entries.value.filter((e) => `${e.name} ${e.id} ${e.category}`.toLowerCase().includes(q))
})
const selectedId = computed({
  get: () => (tab.value === 'wallpaper' ? wallpaperId.value : widgetId.value),
  set: (id: string) => {
    if (tab.value === 'wallpaper') wallpaperId.value = id
    else widgetId.value = id
  },
})

// ---- Compilação (todos os itens, para o status na lista; o escolhido primeiro) ----
const compiled = reactive(new Map<string, LabCompiled>())
const keyOf = (kind: LabKind, id: string) => `${kind}:${id}`

async function compile(entry: LabEntry): Promise<LabCompiled> {
  const key = keyOf(entry.kind, entry.id)
  const cached = compiled.get(key)
  if (cached) return cached
  let result: LabCompiled
  try {
    result = compileEntry(entry.kind, await entry.load(), entry.file)
  } catch (error) {
    result = { ok: false, kind: entry.kind, message: error instanceof Error ? error.message : String(error) }
  }
  if (!result.ok) console.error(`Lab: ${entry.file} não compilou`, result)
  compiled.set(key, result)
  return result
}

function entryOf(kind: LabKind, id: string): LabEntry | undefined {
  return (kind === 'wallpaper' ? wallpaperEntries : widgetEntries).find((e) => e.id === id)
}

onMounted(async () => {
  for (const [kind, id] of [['wallpaper', wallpaperId.value], ['widget', widgetId.value]] as const) {
    const entry = entryOf(kind, id)
    if (entry) await compile(entry)
  }
  if (embedded) return // um lado da comparação só precisa do papel de parede dele
  for (const entry of [...wallpaperEntries, ...widgetEntries]) await compile(entry)
})

const statusOf = (entry: LabEntry) => {
  const result = compiled.get(keyOf(entry.kind, entry.id))
  if (!result) return 'pending'
  return result.ok ? 'ok' : 'error'
}
const failures = computed(() => [...compiled.values()].filter((r) => !r.ok).length)

const wallpaperResult = computed(() => compiled.get(keyOf('wallpaper', wallpaperId.value)))
const widgetResult = computed(() => compiled.get(keyOf('widget', widgetId.value)))
const currentResult = computed(() => (tab.value === 'wallpaper' ? wallpaperResult.value : widgetResult.value))
const currentEntry = computed(() => entryOf(tab.value, selectedId.value))

watch(currentEntry, (entry) => entry && compile(entry), { immediate: true })

// ---- Valores das opções (guardados na sessão, por item) ----
const storageKey = (kind: LabKind, id: string) => `deskweb-lab:${kind}:${id}`

function loadValues(kind: LabKind, id: string, result: LabCompiled | undefined): Record<string, unknown> {
  if (!result?.ok) return {}
  let saved: Record<string, unknown> | null = null
  try {
    saved = JSON.parse(sessionStorage.getItem(storageKey(kind, id)) ?? 'null')
  } catch (error) {
    console.warn('Lab: opções salvas ilegíveis, usando os padrões', error)
  }
  return initialValues(result.options, saved)
}

const wallpaperValues = ref<Record<string, unknown>>({})
const widgetValues = ref<Record<string, unknown>>({})
watch([wallpaperId, wallpaperResult], () => {
  wallpaperValues.value = loadValues('wallpaper', wallpaperId.value, wallpaperResult.value)
}, { immediate: true })
watch([widgetId, widgetResult], () => {
  widgetValues.value = loadValues('widget', widgetId.value, widgetResult.value)
}, { immediate: true })
watch(wallpaperValues, (v) => sessionStorage.setItem(storageKey('wallpaper', wallpaperId.value), JSON.stringify(v)), { deep: true })
watch(widgetValues, (v) => sessionStorage.setItem(storageKey('widget', widgetId.value), JSON.stringify(v)), { deep: true })

// `any` porque o tipo de cada valor depende da opção (o template decide o campo pelo `opt.type`).
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const currentValues = computed<Record<string, any>>(() => (tab.value === 'wallpaper' ? wallpaperValues.value : widgetValues.value))
const optionGroups = computed(() => (currentResult.value?.ok ? groupOptions(currentResult.value.options) : []))

function resetOptions() {
  const result = currentResult.value
  if (!result?.ok) return
  sessionStorage.removeItem(storageKey(tab.value, selectedId.value))
  const values = initialValues(result.options)
  if (tab.value === 'wallpaper') wallpaperValues.value = values
  else widgetValues.value = values
}

// ---- Papel de parede (fundo de tudo) ----
const wallpaperDefinition = shallowRef<WallpaperDefinition | null>(null)
watch(wallpaperResult, (result) => {
  const entry = entryOf('wallpaper', wallpaperId.value)
  if (!entry || !result) return
  if (!result.ok) {
    wallpaperDefinition.value = { id: entry.id, title: entry.name, component: null, css: '', error: lineMessage(result) }
    return
  }
  try {
    wallpaperDefinition.value = { id: entry.id, title: result.manifest.name, component: instantiateWallpaper(result.code, labModules), css: result.css }
  } catch (error) {
    wallpaperDefinition.value = { id: entry.id, title: result.manifest.name, component: null, css: result.css, error: String(error) }
  }
}, { immediate: true })

const screenSize = ref({ width: window.innerWidth, height: window.innerHeight })
const onResize = () => (screenSize.value = { width: window.innerWidth, height: window.innerHeight })
onMounted(() => window.addEventListener('resize', onResize))
onBeforeUnmount(() => window.removeEventListener('resize', onResize))

const lockScreenOptions = computed(() => {
  const result = wallpaperResult.value
  return result?.ok && result.kind === 'wallpaper' ? result.manifest.lockScreen?.options ?? null : null
})
/** O papel de parede escolhido serve para a tela de bloqueio (tem `lockScreen` no manifesto). */
const lockScreenReady = computed(() => lockScreenOptions.value !== null)
const lockScreenOn = computed(() => lockScreen.value && lockScreenReady.value && tab.value === 'wallpaper')
const motionReduced = computed(() => reducedMotion.value || lockScreenOn.value)
watchEffect(() => document.documentElement.classList.toggle(REDUCE_MOTION_CLASS, motionReduced.value))

/** Lugar escolhido no Debug da Cena (`lat`, `lon` e `city` no ?sky=): vence a opção de cidade do papel de parede. */
const debugPlace = computed(() => {
  const q = new URLSearchParams(skySearch.value)
  const lat = Number.parseFloat(q.get('lat') ?? '')
  const lon = Number.parseFloat(q.get('lon') ?? '')
  return Number.isFinite(lat) && Number.isFinite(lon) ? { lat, lon, city: q.get('city') || '' } : null
})

const wallpaperProps = computed<WallpaperProps>(() => {
  const city = (debugPlace.value ?? wallpaperValues.value.city) as { city?: string; lat?: number; lon?: number } | undefined
  // O papel de parede prefere a opção `city` ao `location`: o lugar do Debug substitui as duas.
  const values = debugPlace.value ? { ...wallpaperValues.value, city: debugPlace.value } : wallpaperValues.value
  return {
    options: lockScreenOn.value ? { ...values, ...lockScreenOptions.value } : values,
    system: desk.system.value,
    context: desk.context.value,
    weather: desk.context.value?.weather ?? null,
    location: typeof city?.lat === 'number' && typeof city?.lon === 'number'
      ? { lat: city.lat, lon: city.lon, city: city.city || DEFAULT_LOCATION.city }
      : DEFAULT_LOCATION,
    format: fmt(),
    reducedMotion: motionReduced.value,
    screen: screenSize.value,
  }
})
const isSky = computed(() => wallpaperResult.value?.ok === true && wallpaperResult.value.kind === 'wallpaper' && wallpaperResult.value.manifest.category === 'sky')
const showSkyDebug = computed(() => isSky.value && showWallpaper.value)
const showWallpaper = computed(() => tab.value === 'wallpaper' || !plainBackground.value)

// ---- Widget (por cima do papel de parede, no tamanho escolhido em quadros) ----
const cols = ref(2)
const rows = ref(2)
const cell = ref(120)
const gap = 12

watch(widgetResult, (result) => {
  if (!result?.ok || result.kind !== 'widget') return
  cols.value = result.manifest.size.default.w
  rows.value = result.manifest.size.default.h
}, { immediate: true })

const widgetLimits = computed(() =>
  widgetResult.value?.ok && widgetResult.value.kind === 'widget'
    ? widgetResult.value.manifest.size
    : { min: { w: 1, h: 1 }, max: { w: 12, h: 12 } },
)

const widgetDefinition = computed(() => {
  const result = widgetResult.value
  const entry = entryOf('widget', widgetId.value)
  if (!result || !entry) return undefined
  if (!result.ok || result.kind !== 'widget') {
    return widgetFor(entry.id, {
      [entry.id]: { name: entry.name, min: { w: 1, h: 1 }, max: { w: 12, h: 12 }, defaults: {}, error: result.ok ? undefined : lineMessage(result) },
    })
  }
  const { manifest, code, css } = result
  return widgetFor(entry.id, {
    [entry.id]: { name: manifest.name, code, css, min: manifest.size.min, max: manifest.size.max, defaults: {} },
  })
})

const widgetBox = computed(() => ({
  width: cols.value * cell.value + (cols.value - 1) * gap,
  height: rows.value * cell.value + (rows.value - 1) * gap,
}))

const widgetProps = computed<WidgetProps>(() => ({
  size: { cols: cols.value, rows: rows.value, ...widgetBox.value },
  options: widgetValues.value as Record<string, WidgetOptionValue>,
  system: desk.system.value,
  context: desk.context.value,
  format: fmt(),
}))

// ---- Utilidades ----
function lineMessage(result: { message: string; line?: number }): string {
  return result.line ? `Linha ${result.line}: ${result.message}` : result.message
}

function step(delta: number) {
  const list = filtered.value
  if (!list.length) return
  const i = list.findIndex((e) => e.id === selectedId.value)
  const next = list[(i + delta + list.length) % list.length]
  if (next) selectedId.value = next.id
}

function onKey(event: KeyboardEvent) {
  const target = event.target as HTMLElement | null
  if (target && ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName)) return
  if (event.key === 'h' || event.key === 'H') panelOpen.value = !panelOpen.value
  else if (event.key === '[') step(-1)
  else if (event.key === ']') step(1)
}
onMounted(() => window.addEventListener('keydown', onKey))
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))

function cityField(key: string, field: 'city' | 'lat' | 'lon', raw: string) {
  const values = currentValues.value
  const current = (values[key] as Record<string, unknown> | null) ?? { ...DEFAULT_LOCATION }
  values[key] = { ...current, [field]: field === 'city' ? raw : Number(raw) }
}

function toggleChoice(key: string, value: string, on: boolean) {
  const values = currentValues.value
  const list = Array.isArray(values[key]) ? (values[key] as string[]) : []
  values[key] = on ? [...new Set([...list, value])] : list.filter((v) => v !== value)
}
</script>

<template>
  <div class="lab">
    <div v-if="comparing && tab === 'wallpaper'" class="compare" :style="{ right: panelOpen ? '340px' : '0' }">
      <figure>
        <iframe :src="frames.a" title="Lado A" />
        <figcaption>A</figcaption>
      </figure>
      <figure>
        <iframe :src="frames.b" title="Lado B" />
        <figcaption>B · {{ compareClimate ? CLIMATE_TITLES[compareClimate as keyof typeof CLIMATE_TITLES] : 'mesmo clima' }}{{ compareTime ? ` · ${compareTime}` : '' }}</figcaption>
      </figure>
    </div>
    <WallpaperHost
      v-else-if="showWallpaper && wallpaperDefinition"
      :key="wallpaperDefinition.id"
      :definition="wallpaperDefinition"
      :wallpaper-props="wallpaperProps"
    />
    <div v-else class="plain" />

    <div v-if="tab === 'widget' && widgetDefinition" class="widget-stage" :style="{ right: panelOpen ? '340px' : '0' }">
      <div class="widget-frame" :style="{ width: `${widgetBox.width}px`, height: `${widgetBox.height}px` }">
        <WidgetHost :key="widgetId" :definition="widgetDefinition" :widget-props="widgetProps" />
      </div>
      <span class="widget-size">{{ cols }}×{{ rows }} · {{ Math.round(widgetBox.width) }}×{{ Math.round(widgetBox.height) }} px</span>
    </div>

    <div v-if="recording" class="rec">● Gravando · {{ recording }} s</div>
    <button v-if="!panelOpen && !embedded && !recording" class="reopen" title="Mostrar painel (H)" @click="panelOpen = true">Lab</button>

    <aside v-if="panelOpen" class="panel">
      <header>
        <strong>DeskWeb Lab</strong>
        <span v-if="failures" class="badge error">{{ failures }} com erro</span>
        <button class="ghost" title="Esconder painel (H)" @click="panelOpen = false">×</button>
      </header>

      <nav class="tabs">
        <button :class="{ active: tab === 'wallpaper' }" @click="tab = 'wallpaper'">Papéis de parede ({{ wallpaperEntries.length }})</button>
        <button :class="{ active: tab === 'widget' }" @click="tab = 'widget'">Widgets ({{ widgetEntries.length }})</button>
      </nav>

      <label class="sr-only" for="lab-search">Buscar</label>
        <input id="lab-search" v-model="query" class="search" type="search" placeholder="Buscar…  ([ e ] navegam)" />

      <ul class="list">
        <li
          v-for="entry in filtered"
          :key="entry.id"
          :class="{ selected: entry.id === selectedId }"
          :title="entry.file"
          @click="selectedId = entry.id"
        >
          <i :class="['dot', statusOf(entry)]" />
          <span class="name">{{ entry.name }}</span>
          <small v-if="entry.unlisted" class="tag">fora do index</small>
          <small v-else class="muted">{{ entry.category }}</small>
        </li>
      </ul>

      <section v-if="currentResult && !currentResult.ok" class="compile-error">
        <b>Não compilou: {{ currentEntry?.file }}</b>
        <pre>{{ lineMessage(currentResult) }}</pre>
      </section>

      <section class="block">
        <h4>Simulação</h4>
        <label class="row"><input v-model="alert" type="checkbox" /> Mac sob carga (CPU alta, bateria fraca)</label>
        <label class="row" title="Faixa inventada com capa e minutagem; os controles dos widgets tocam, pausam, avançam e pulam"><input v-model="music" type="checkbox" /> Tocando música</label>
        <label class="row" title="Um agente esperando resposta, um trabalhando e um pronto"><input v-model="agents" type="checkbox" /> Agentes de IA</label>
        <label class="row"><input v-model="reducedMotion" type="checkbox" /> Reduzir movimento</label>
        <label class="row"><input v-model="meetingCalm" type="checkbox" /> Em reunião (menos movimento)</label>
        <label v-if="tab === 'wallpaper'" class="row" :title="lockScreenReady ? '' : 'Este papel de parede não tem lockScreen no manifesto'">
          <input v-model="lockScreen" type="checkbox" :disabled="!lockScreenReady" /> Tela de bloqueio (como a foto sai)
        </label>
        <label v-if="tab === 'widget'" class="row"><input v-model="plainBackground" type="checkbox" /> Fundo liso (sem papel de parede)</label>
      </section>

      <section class="block">
        <h4>Gravar e comparar</h4>
        <div class="row">
          <button :disabled="!!recording" title="O Chrome pergunta o que gravar: escolha esta aba" @click="record(10)">Gravar 10 s</button>
          <button :disabled="!!recording" @click="record(30)">30 s</button>
        </div>
        <small v-if="recordError" class="muted">Não gravou: {{ recordError }}</small>
        <template v-if="tab === 'wallpaper'">
          <label class="row"><input v-model="comparing" type="checkbox" /> Comparar lado a lado (A | B)</label>
          <template v-if="comparing">
            <label class="row">Clima do B
              <select v-model="compareClimate">
                <option value="">o mesmo do A</option>
                <option v-for="c in climateChoices" :key="c.id" :value="c.id">{{ c.label }}</option>
              </select>
            </label>
            <label class="row">Hora do B <input v-model="compareTime" type="time" /></label>
            <small class="muted">O A segue o Debug da Cena; o B é o mesmo com clima e hora trocados. Os efeitos vão para os dois.</small>
          </template>
        </template>
      </section>

      <details v-if="showSkyDebug" class="block sky-debug" open>
        <summary>Debug da Cena (hora, velocidade, clima, lua…)</summary>
        <SkyDebugMenu
          embedded
          :search="skySearch"
          :landscape="skyLandscape"
          @update-search="skySearch = $event"
          @trigger-rare="triggerRare"
        />
      </details>

      <section v-if="tab === 'widget'" class="block">
        <h4>Tamanho</h4>
        <label class="row">Colunas
          <input v-model.number="cols" type="number" :min="widgetLimits.min.w" :max="widgetLimits.max.w" />
        </label>
        <label class="row">Linhas
          <input v-model.number="rows" type="number" :min="widgetLimits.min.h" :max="widgetLimits.max.h" />
        </label>
        <label class="row">Quadro
          <input v-model.number="cell" type="range" min="80" max="200" step="4" /> {{ cell }} px
        </label>
      </section>

      <section v-for="g in optionGroups" :key="g.group" class="block">
        <h4>{{ g.group }}</h4>
        <template v-for="opt in g.options" :key="opt.key">
          <div v-if="isVisible(opt, currentValues)" class="field">
            <label v-if="opt.type === 'toggle'" class="row">
              <input v-model="currentValues[opt.key]" type="checkbox" /> {{ opt.label }}
            </label>
            <template v-else>
              <label class="label" :for="fieldId(opt.key)">{{ opt.label }}<code>{{ opt.key }}</code></label>
              <div v-if="opt.type === 'range'" class="row">
                <input :id="fieldId(opt.key)" v-model.number="currentValues[opt.key]" type="range" :min="opt.min" :max="opt.max" :step="opt.step ?? 1" />
                <span class="muted">{{ currentValues[opt.key] }}{{ opt.unit ?? '' }}</span>
              </div>
              <input v-else-if="opt.type === 'number'" :id="fieldId(opt.key)" v-model.number="currentValues[opt.key]" type="number" :min="opt.min" :max="opt.max" :step="opt.step" />
              <select v-else-if="opt.type === 'select'" :id="fieldId(opt.key)" v-model="currentValues[opt.key]">
                <option v-for="c in opt.choices" :key="c.value" :value="c.value">{{ c.label }}</option>
              </select>
              <div v-else-if="opt.type === 'multiselect'" class="choices">
                <label v-for="c in opt.choices" :key="c.value" class="row">
                  <input
                    type="checkbox"
                    :checked="Array.isArray(currentValues[opt.key]) && (currentValues[opt.key] as string[]).includes(c.value)"
                    @change="toggleChoice(opt.key, c.value, ($event.target as HTMLInputElement).checked)"
                  />
                  {{ c.label }}
                </label>
              </div>
              <div v-else-if="opt.type === 'city'" class="city">
                <input :id="fieldId(opt.key)" :value="(currentValues[opt.key] as any)?.city ?? ''" placeholder="Cidade" @change="cityField(opt.key, 'city', ($event.target as HTMLInputElement).value)" />
                <label class="sr-only" :for="fieldId(opt.key) + '-lat'">Latitude</label>
                <input :id="fieldId(opt.key) + '-lat'" :value="(currentValues[opt.key] as any)?.lat ?? ''" type="number" step="0.01" placeholder="lat" @change="cityField(opt.key, 'lat', ($event.target as HTMLInputElement).value)" />
                <label class="sr-only" :for="fieldId(opt.key) + '-lon'">Longitude</label>
                <input :id="fieldId(opt.key) + '-lon'" :value="(currentValues[opt.key] as any)?.lon ?? ''" type="number" step="0.01" placeholder="lon" @change="cityField(opt.key, 'lon', ($event.target as HTMLInputElement).value)" />
              </div>
              <input v-else-if="opt.type === 'color'" :id="fieldId(opt.key)" v-model="currentValues[opt.key]" type="color" />
              <input v-else-if="opt.type === 'date'" :id="fieldId(opt.key)" v-model="currentValues[opt.key]" type="date" />
              <textarea v-else-if="opt.multiline" :id="fieldId(opt.key)" v-model="currentValues[opt.key]" rows="3" />
              <input v-else :id="fieldId(opt.key)" v-model="currentValues[opt.key]" type="text" />
            </template>
          </div>
        </template>
      </section>

      <footer v-if="currentResult?.ok">
        <button @click="resetOptions">Restaurar padrões</button>
        <span class="muted">{{ currentEntry?.file }}</span>
      </footer>
    </aside>
  </div>
</template>

<style>
html, body { margin: 0; height: 100%; background: #05070c; overflow: hidden; }
</style>

<style scoped>
.lab { position: relative; width: 100vw; height: 100vh; font: 12px/1.4 Inter, -apple-system, sans-serif; color: #e6e9f0; }
.plain { position: absolute; inset: 0; background: radial-gradient(circle at 50% 30%, #1b2236, #070910); }
.widget-stage { position: absolute; z-index: 500; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px; pointer-events: none; }
.widget-frame { pointer-events: auto; outline: 1px dashed rgba(255, 255, 255, 0.18); outline-offset: 4px; }
.widget-size { color: rgba(255, 255, 255, 0.55); font-variant-numeric: tabular-nums; }
.sky-debug summary { cursor: pointer; margin: 4px 0 8px; font-size: 11px; text-transform: uppercase; letter-spacing: 0.06em; color: rgba(255, 255, 255, 0.55); }
.reopen { position: fixed; bottom: 12px; right: 12px; z-index: 1000; }
.compare { position: fixed; inset: 0; display: flex; gap: 2px; background: #000; }
.compare figure { position: relative; flex: 1; margin: 0; }
.compare iframe { width: 100%; height: 100%; border: 0; display: block; }
.compare figcaption {
  position: absolute; top: 8px; left: 8px; padding: 2px 8px; border-radius: 6px;
  font-size: 11px; color: #fff; background: rgba(0, 0, 0, 0.55); pointer-events: none;
}
.rec {
  position: fixed; top: 10px; left: 50%; transform: translateX(-50%); z-index: 1001; padding: 3px 10px;
  border-radius: 6px; font-size: 11px; color: #fff; background: rgba(200, 30, 30, 0.8); pointer-events: none;
}
.panel {
  position: fixed; z-index: 1000; top: 0; right: 0; bottom: 0; width: 340px; box-sizing: border-box; overflow-y: auto;
  padding: 12px; display: flex; flex-direction: column; gap: 10px;
  background: rgba(14, 17, 26, 0.88); backdrop-filter: blur(18px); border-left: 1px solid rgba(255, 255, 255, 0.08);
}
.panel > * { flex-shrink: 0; }
header { display: flex; align-items: center; gap: 8px; }
header strong { flex: 1; font-size: 13px; }
button { font: inherit; color: inherit; background: rgba(255, 255, 255, 0.08); border: 1px solid rgba(255, 255, 255, 0.12); border-radius: 6px; padding: 4px 10px; cursor: pointer; }
button.ghost { background: none; border: none; font-size: 16px; padding: 0 4px; }
.tabs { display: flex; gap: 6px; }
.tabs button { flex: 1; }
.tabs button.active { background: #2f5bd8; border-color: #2f5bd8; }
input, select, textarea { font: inherit; color: inherit; background: rgba(255, 255, 255, 0.06); border: 1px solid rgba(255, 255, 255, 0.12); border-radius: 6px; padding: 4px 6px; box-sizing: border-box; }
input[type='checkbox'], input[type='range'], input[type='color'] { padding: 0; }
.search { width: 100%; }
.list { list-style: none; margin: 0; padding: 0; max-height: 34vh; overflow-y: auto; border: 1px solid rgba(255, 255, 255, 0.08); border-radius: 8px; }
.list li { display: flex; align-items: center; gap: 8px; padding: 5px 8px; cursor: pointer; }
.list li:hover { background: rgba(255, 255, 255, 0.05); }
.list li.selected { background: rgba(47, 91, 216, 0.35); }
.name { flex: 1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.dot { width: 7px; height: 7px; border-radius: 50%; flex: none; background: #666; }
.dot.ok { background: #34c759; }
.dot.error { background: #ff453a; }
.tag { color: #ffd60a; }
.muted { color: rgba(255, 255, 255, 0.5); }
.badge.error { background: rgba(255, 69, 58, 0.2); color: #ff8a80; border-radius: 10px; padding: 1px 8px; }
.compile-error { border: 1px dashed rgba(255, 69, 58, 0.7); background: rgba(30, 8, 8, 0.6); color: #ff8a80; border-radius: 8px; padding: 8px 10px; }
.compile-error pre { margin: 6px 0 0; white-space: pre-wrap; font: 11px ui-monospace, monospace; }
.block h4 { margin: 4px 0 6px; font-size: 11px; text-transform: uppercase; letter-spacing: 0.06em; color: rgba(255, 255, 255, 0.55); }
.row { display: flex; align-items: center; gap: 8px; margin: 3px 0; }
.row input[type='number'] { width: 64px; margin-left: auto; }
.row input[type='range'] { flex: 1; }
.field { margin: 6px 0; display: flex; flex-direction: column; gap: 3px; }
.field > input, .field > select, .field > textarea { width: 100%; }
.label { display: flex; justify-content: space-between; gap: 8px; }
.label code { color: rgba(255, 255, 255, 0.35); font-size: 10px; }
.city { display: grid; grid-template-columns: 1fr 64px 64px; gap: 4px; }
/* Rótulo só para leitores de tela (fora do fluxo, não ocupa célula da grade). */
.sr-only { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
footer { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-top: auto; padding-top: 8px; border-top: 1px solid rgba(255, 255, 255, 0.08); }
</style>
