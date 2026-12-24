<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, type Component } from 'vue'
import { t } from '../i18n/messages'
import ActiveProfile from './ActiveProfile.vue'
import AboutPane from './AboutPane.vue'
import AccountsPane from './AccountsPane.vue'
import AgentsPane from './AgentsPane.vue'
import BackupPane from './BackupPane.vue'
import EnergyPane from './EnergyPane.vue'
import GalleryPane from './GalleryPane.vue'
import GuidePane from './GuidePane.vue'
import { WALLPAPER_GUIDE, WIDGET_GUIDE, type Guide } from './guides'
import LanguagePane from './LanguagePane.vue'
import LockScreenPane from './LockScreenPane.vue'
import MetricsPane from './MetricsPane.vue'
import { createModel } from './model'
import { FOOTER, GROUPS } from './panes'
import ParamsPane from './ParamsPane.vue'
import ProfileBanner from './ProfileBanner.vue'
import ProfilesPane from './ProfilesPane.vue'
import ScreensPane from './ScreensPane.vue'
import WallpapersPane from './WallpapersPane.vue'
import WidgetsPane from './WidgetsPane.vue'
import './style.css'

const READY: Record<string, Component> = {
  wallpapers: WallpapersPane,
  lockScreen: LockScreenPane,
  widgets: WidgetsPane,
  accounts: AccountsPane,
  gallery: GalleryPane,
  metrics: MetricsPane,
  screens: ScreensPane,
  agents: AgentsPane,
  params: ParamsPane,
  profiles: ProfilesPane,
  backup: BackupPane,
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
  const pane = [...GROUPS.flatMap((g) => g.panes), ...FOOTER].find((p) => p.id === id)
  if (pane) select(pane)
}
function select(pane: typeof current.value) {
  current.value = pane
  void scrollToTop()
}

// A bandeja também muda os ajustes: relê quando a janela volta a ser usada.
const load = () => void model.load()
let timer: ReturnType<typeof setInterval> | undefined
// A bandeja abre a janela já numa tela (desktop/src/settings_window.rs).
const host = window as unknown as { deskwebArguments?: { pane?: string }; deskwebGo?: typeof go }
onMounted(() => {
  host.deskwebGo = go
  go(host.deskwebArguments?.pane ?? '')
  load()
  void model.refreshStatus()
  window.addEventListener('focus', load)
  timer = setInterval(() => {
    if (!document.hidden && ['wallpapers', 'metrics', 'energy'].includes(current.value.id)) void model.refreshStatus()
    if (!document.hidden && current.value.id === 'profiles') void model.refreshProfiles()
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
      <ActiveProfile v-if="overview" :model="model" @go="go" />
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
          <ProfileBanner v-if="current.perProfile" :model="model" />
          <GuidePane v-if="GUIDES[current.id]" :key="current.id" :guide="GUIDES[current.id]!" @go="go" />
          <component :is="READY[current.id]" v-else-if="current.ready" :key="current.perProfile ? `${current.id} ${overview.editing}` : current.id" :model="model" @top="scrollToTop" @go="go" />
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
