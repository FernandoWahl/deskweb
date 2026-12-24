<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, type Component } from 'vue'
import { t } from '../i18n/messages'
import AboutPane from './AboutPane.vue'
import EnergyPane from './EnergyPane.vue'
import GuidePane from './GuidePane.vue'
import { WALLPAPER_GUIDE, WIDGET_GUIDE, type Guide } from './guides'
import LanguagePane from './LanguagePane.vue'
import MetricsPane from './MetricsPane.vue'
import { createModel } from './model'
import { FOOTER, GROUPS } from './panes'
import ParamsPane from './ParamsPane.vue'
import ScreensPane from './ScreensPane.vue'
import WallpapersPane from './WallpapersPane.vue'

const READY: Record<string, Component> = {
  wallpapers: WallpapersPane,
  metrics: MetricsPane,
  screens: ScreensPane,
  params: ParamsPane,
  energy: EnergyPane,
  language: LanguagePane,
  about: AboutPane,
}
const GUIDES: Record<string, Guide> = { wallpaperGuide: WALLPAPER_GUIDE, widgetGuide: WIDGET_GUIDE }

const model = createModel()
const { overview, draft, message, hasChanges } = model
const current = ref(GROUPS[0]!.panes[0]!)
const content = ref<HTMLElement | null>(null)
const statusText = computed(() => message.value || t('Nada é gravado até salvar.'))

async function scrollToTop() {
  await nextTick()
  if (content.value) content.value.scrollTop = 0
}
function go(id: string) {
  const pane = GROUPS.flatMap((g) => g.panes).find((p) => p.id === id)
  if (pane) select(pane)
}
function select(pane: typeof current.value) {
  current.value = pane
  void scrollToTop()
}

// A bandeja também muda os ajustes: relê quando a janela volta a ser usada.
const load = () => void model.load()
let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  load()
  void model.refreshStatus()
  window.addEventListener('focus', load)
  timer = setInterval(() => {
    if (!document.hidden && ['metrics', 'energy'].includes(current.value.id)) void model.refreshStatus()
  }, 1000)
})
onBeforeUnmount(() => {
  window.removeEventListener('focus', load)
  clearInterval(timer)
})
</script>

<template>
  <div class="window">
    <nav :aria-label="t('Ajustes do DeskWeb')">
      <div class="app">
        <img :src="'icon.png'" alt="" width="32" height="32" />
        <div>
          <strong>DeskWeb</strong>
          <small v-if="overview">{{ t('Versão {version}', { version: overview.version }) }}</small>
        </div>
      </div>
      <div class="groups">
        <template v-for="group in GROUPS" :key="group.title">
          <h2 v-if="group.title">{{ t(group.title) }}</h2>
          <button v-for="p in group.panes" :key="p.id" type="button" :class="{ soon: !p.ready }" :aria-current="p.id === current.id ? 'page' : undefined" @click="select(p)">
            <span class="icon" aria-hidden="true">{{ p.icon }}</span>{{ t(p.title) }}
          </button>
        </template>
      </div>
      <div class="footer">
        <button v-for="p in FOOTER" :key="p.id" type="button" :class="{ soon: !p.ready }" :aria-current="p.id === current.id ? 'page' : undefined" @click="select(p)">
          <span class="icon" aria-hidden="true">{{ p.icon }}</span>{{ t(p.title) }}
        </button>
      </div>
    </nav>

    <main>
      <h1>{{ t(current.title) }}</h1>
      <div ref="content" class="content">
        <template v-if="overview && draft">
          <GuidePane v-if="GUIDES[current.id]" :key="current.id" :guide="GUIDES[current.id]!" @go="go" />
          <component :is="READY[current.id]" v-else-if="current.ready" :key="current.id" :model="model" @top="scrollToTop" />
          <div v-else class="empty">
            <span class="icon" aria-hidden="true">{{ current.icon }}</span>
            <strong>{{ t('Ainda não disponível no Windows') }}</strong>
            <span>{{ t('Esta parte já existe no app do Mac e chega aqui em uma próxima versão.') }}</span>
          </div>
        </template>
        <p v-else-if="message" role="alert">{{ message }}</p>
      </div>
      <footer v-if="current.editable">
        <span role="status">{{ statusText }}</span>
        <button type="button" :disabled="!hasChanges" @click="model.revert">{{ t('Reverter') }}</button>
        <button type="button" class="primary" :disabled="!hasChanges" @click="model.save">{{ t('Salvar') }}</button>
      </footer>
    </main>
  </div>
</template>

<style>
:root {
  color-scheme: light dark;
  --bg: #f3f3f3; --card: #fff; --text: #1b1b1b; --dim: #5f5f5f; --line: #dcdcdc; --hover: #e9e9e9; --accent: #005fb8; --on-accent: #fff; --good: #0f7b0f; --bad: #c42b1c;
  font: 14px/1.4 'Segoe UI Variable Text', 'Segoe UI', system-ui, sans-serif;
}
@media (prefers-color-scheme: dark) {
  :root { --bg: #202020; --card: #2b2b2b; --text: #fff; --dim: #b4b4b4; --line: #3d3d3d; --hover: #383838; --accent: #60cdff; --on-accent: #000; --good: #6ccb5f; --bad: #ff99a4; }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--text); accent-color: var(--accent); user-select: none; }
small { display: block; color: var(--dim); font-size: 12px; font-weight: 400; }
.icon { flex: none; font-family: 'Segoe Fluent Icons', 'Segoe MDL2 Assets'; font-size: 16px; line-height: 1; }

.window { display: grid; grid-template-columns: 250px 1fr; height: 100vh; }
nav { display: flex; flex-direction: column; min-height: 0; border-right: 1px solid var(--line); }
.app { display: flex; align-items: center; gap: 10px; padding: 16px 16px 10px; }
.groups { flex: 1; min-height: 0; overflow-y: auto; padding: 0 8px 8px; }
.footer { padding: 8px; border-top: 1px solid var(--line); }
nav h2 { margin: 8px 0 2px; padding: 0 10px; color: var(--dim); font-size: 12px; font-weight: 600; }
nav button { position: relative; display: flex; align-items: center; gap: 12px; width: 100%; padding: 4px 10px; border-color: transparent; background: none; text-align: left; white-space: nowrap; }
nav button.soon { color: var(--dim); }
nav button[aria-current] { background: var(--hover); }
nav button[aria-current]::before { content: ''; position: absolute; left: 0; top: 6px; bottom: 6px; width: 3px; border-radius: 2px; background: var(--accent); }

main { display: flex; flex-direction: column; min-width: 0; min-height: 0; }
h1 { margin: 0; padding: 18px 24px 12px; font-size: 22px; font-weight: 600; }
h2 { margin: 0; font-size: 15px; font-weight: 600; }
h3 { margin: 0 0 8px; font-size: 13px; font-weight: 600; color: var(--dim); }
.content { flex: 1; overflow-y: auto; padding: 4px 24px 24px; }
main > footer { display: flex; align-items: center; gap: 8px; padding: 12px 24px; border-top: 1px solid var(--line); }
main > footer span { flex: 1; color: var(--dim); }

.stack { display: flex; flex-direction: column; gap: 18px; }
.intro { margin: 0; color: var(--dim); }
.card { background: var(--card); border: 1px solid var(--line); border-radius: 8px; }
.list > * { padding: 11px 16px; }
.list > * + * { border-top: 1px solid var(--line); }
.row { display: flex; align-items: center; justify-content: space-between; gap: 16px; }
.list > .row { min-height: 52px; }
.label { min-width: 0; }
.note { margin: 6px 4px 0; }
.badge { flex: none; display: inline-block; padding: 2px 8px; border-radius: 10px; background: var(--hover); color: var(--dim); font-size: 12px; }
.badge.on { color: var(--good); font-weight: 600; }
.empty { display: grid; justify-items: center; gap: 6px; margin: 0; padding: 40px 24px; border: 1px dashed var(--line); border-radius: 8px; color: var(--dim); text-align: center; }
.empty .icon { font-size: 30px; }

button, select, input[type='text'], input[type='search'], input[type='number'] { font: inherit; color: inherit; background: var(--card); border: 1px solid var(--line); border-radius: 5px; padding: 5px 12px; }
button:not(:disabled):hover { background: var(--hover); }
button:disabled { opacity: 0.5; }
button.primary { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
button.primary:not(:disabled):hover { background: var(--accent); filter: brightness(1.08); }
:focus-visible { outline: 2px solid var(--accent); outline-offset: 1px; }
input[role='switch'] { appearance: none; flex: none; position: relative; width: 40px; height: 20px; margin: 0; border: 1px solid var(--dim); border-radius: 10px; }
input[role='switch']::before { content: ''; position: absolute; top: 3px; left: 3px; width: 12px; height: 12px; border-radius: 50%; background: var(--dim); transition: transform 0.12s; }
input[role='switch']:checked { background: var(--accent); border-color: var(--accent); }
input[role='switch']:checked::before { background: var(--on-accent); transform: translateX(20px); }
output { min-width: 44px; text-align: right; color: var(--dim); font-variant-numeric: tabular-nums; }
@media (prefers-reduced-motion: reduce) { * { transition: none !important; } }
</style>
