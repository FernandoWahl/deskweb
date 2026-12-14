<script setup lang="ts">
import { setFormat } from './i18n/format'
import { t } from './i18n/messages'
import { computed, ref, watchEffect } from 'vue'
import type { WidgetLayer as Layer, WidgetPlacement } from './deskweb/types'
import WidgetLayer from './widgets/WidgetLayer.vue'
import { demoGrid } from './widgets/layout'
import SkyScene from './sky/SkyScene.vue'
import SkyDebugMenu from './sky/SkyDebugMenu.vue'
import PanelScene from './panel/PanelScene.vue'
import { isPanel, resolvePanelOptions } from './panel/panel'
import { parseSimulation } from './sky/clock'
import { isDebugEnabled, parseDebugOverrides, type RareEventId, type RareEventTrigger } from './sky/debug'
import { REDUCE_MOTION_CLASS } from './sky/recurring'
import { resolveOptions } from './sky/options'
import { useDeskweb } from './deskweb/useDeskweb'

// Ajustes vêm do DeskWeb (window.deskweb.settings, ao vivo). Na URL, para testar:
// ?lat=-23.55&lon=-46.63&city=São Paulo, ?at=2026-12-25T21:30 (hora fixa) e &speed=600 (tempo acelerado),
// ?meteors=often (estrela cadente e avião a cada poucos segundos),
// ?landscape=mountains|hills|dunes|sea|city|forest|lake|field, ?sunpath=0 (sem o pontilhado do sol),
// ?weather=clear|partly|cloudy|fog|drizzle|rain|showers|storm|snow|wind|heat|frost|rainbow (&temp=35),
// ?season=spring|summer|autumn|winter. `meteors=often` também apressa os bichos e eventos raros.
// Painel do Mac: ?template=panel&groups=cpu,memory&layout=column&clock=0&charts=0&alerts=0 (&demo ou &demo=alert
// fora do app, para dados de exemplo).
const { context, system, version } = useDeskweb()
// Idioma e formatos escolhidos no app (Ajustes › Idioma e formatos); sem o app, vale a URL.
watchEffect(() => setFormat(context.value?.format))
// Ajustes › Energia › Movimento reduzido: a classe liga as mesmas regras do "Reduzir movimento" do macOS.
watchEffect(() => document.documentElement.classList.toggle(REDUCE_MOTION_CLASS, !!context.value?.reducedMotion))
const search = ref(window.location.search)
function updateSearch(next: string) {
  search.value = next
  const url = `${window.location.pathname}${next}${window.location.hash}`
  window.history.replaceState(null, '', url)
}
window.addEventListener('popstate', () => {
  search.value = window.location.search
})

const panel = computed(() => isPanel(search.value, context.value?.settings))
const place = computed(() => (context.value ? `${context.value.screen.name} · ${t('Tela {n}', { n: context.value.screen.index })}` : ''))
const panelOptions = computed(() => resolvePanelOptions(search.value, context.value?.settings))

// Widgets: o app manda a camada em `window.deskweb.widgets`. Fora dele, ?widgets=demo (&edit) monta um exemplo.
const params = new URLSearchParams(window.location.search)
const demo = ref<Layer | null>(
  params.get('widgets') === 'demo'
    ? {
        grid: demoGrid(window.innerWidth, window.innerHeight),
        items: [
          { id: 'demo-clock', widget: 'clock', x: 0, y: 0, w: 3, h: 2 },
          { id: 'demo-cpu', widget: 'cpu', x: 0, y: 2, w: 2, h: 2 },
        ],
        editing: params.has('edit'),
        // Só para a engrenagem de Opções aparecer no exemplo.
        definitions: { clock: { name: 'clock', min: { w: 2, h: 1 }, max: { w: 6, h: 4 }, defaults: { cidade: '' } } },
      }
    : null,
)
const layer = computed(() => context.value?.widgets ?? demo.value)
function demoLayout(items: WidgetPlacement[]) {
  if (demo.value) demo.value = { ...demo.value, items }
}
function demoRemove(id: string) {
  if (demo.value) demo.value = { ...demo.value, items: demo.value.items.filter((i) => i.id !== id) }
}
function demoDone() {
  if (demo.value) demo.value = { ...demo.value, editing: false }
}
const options = computed(() => resolveOptions(search.value, context.value))
const simulation = computed(() => parseSimulation(search.value))
const debugOverrides = computed(() => parseDebugOverrides(search.value))
const showDebug = computed(() => !panel.value && isDebugEnabled(search.value, version.value))
const rareEvent = ref<RareEventTrigger | null>(null)
let rareSeq = 0
function triggerRare(kind: RareEventId) {
  rareEvent.value = { seq: ++rareSeq, kind }
}
</script>

<template>
  <PanelScene v-if="panel" :options="panelOptions" :snapshot="system" :place="place" />
  <SkyScene
    v-else
    :location="options.location"
    :simulation="simulation"
    :info="options.info"
    :info-bottom="options.infoBottom"
    :context-label="options.contextLabel"
    :show-clock="options.clock"
    :show-date="options.date"
    :show-place="options.place"
    :meteors-often="debugOverrides.meteorsOften"
    :landscape="options.landscape"
    :sun-path="options.sunPath"
    :weather="options.weather"
    :weather-effects="options.weatherEffects"
    :weather-info="options.weatherInfo"
    :season="options.season"
    :cpu-override="debugOverrides.cpu"
    :traffic-override="debugOverrides.traffic"
    :agents-override="debugOverrides.agents"
    :moon-phase-override="debugOverrides.moonPhase"
    :rare-event="rareEvent"
  />
  <SkyDebugMenu
    v-if="showDebug"
    :search="search"
    @update-search="updateSearch"
    @trigger-rare="triggerRare"
  />
  <WidgetLayer v-if="layer" :layer="layer" :system="system" :context="context" @layout="demoLayout" @done="demoDone" @remove="demoRemove" />
</template>
