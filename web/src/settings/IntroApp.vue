<script setup lang="ts">
// Apresentação da primeira abertura (OnboardingController.swift): o que o app faz, o que ele pode pedir e a primeira cena.
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { t } from '../i18n/messages'
import {
  chooseBackup, closeBackup, closeWindow, installWallpaper, openPlace, readBackup, readSettings, readStatus, readWallpapers, restoreBackup, saveSettings,
  startWithSystem, unlockBackup, useTheme, type BackupView, type Overview, type Settings, type Status, type ThemeCard,
} from './app'
import { filled } from './backup'
import IntroRestore from './IntroRestore.vue'
import IntroSky from './IntroSky.vue'
import ScenePreview from './ScenePreview.vue'
import ThemePreview from './ThemePreview.vue'
import { nameOf, previewOf, type Scene } from './scenes'
import { followLanguage } from './window'

const STEPS = ['welcome', 'features', 'interaction', 'permissions', 'scene'] as const
const FEATURES = [
  { icon: '\ue706', title: 'Papéis de parede vivos', text: 'O céu segue a hora, o clima e a lua da sua cidade.' },
  { icon: '\ue80a', title: 'Widgets na mesa', text: 'Clima, agenda, o estado do computador e avisos dos seus scripts.' },
  { icon: '\ue72e', title: 'Tela de bloqueio', text: 'Uma foto da cena com o computador bloqueado. Você liga em Ajustes.' },
  { icon: '\ue8ab', title: 'Perfis', text: 'Trabalho, casa, reunião: a mesa muda sozinha pela rede ou pela agenda.' },
]
const INTERACTION = [
  { icon: '\ue7c9', title: 'Use os widgets', text: 'Clique nos botões e nos links, direto na mesa.' },
  { icon: '\ue8fd', title: 'Menu da mesa', text: 'O botão direito adiciona, configura e remove widgets.' },
  { icon: '\ue718', title: 'Sempre ligado, se quiser', text: 'Em Ajustes › Geral e Sobre.' },
]

const step = ref(0)
const overview = ref<Overview>()
const status = ref<Status>()
const backup = ref<BackupView>()
const scenes = ref<Scene[]>([])
/** Id de uma cena ou, com `THEME`, a chave de um tema pronto. */
const scene = ref<string>()
const THEME = 'tema:'
const themes = ref<ThemeCard[]>([])
const password = ref('')
const wanted = ref<string[]>([])
const busy = ref(false)
const message = ref('')

const name = computed(() => STEPS[step.value]!)
const phase = computed(() => backup.value?.phase.kind ?? 'idle')
const restoring = computed(() => name.value === 'scene' && phase.value !== 'idle')
const keys = computed(() => overview.value?.shortcuts.interactive.split('+') ?? [])
/** Só o que dá para usar: o que não compilou fica de fora. */
const choices = computed(() => scenes.value.filter((s) => s.use || (s.entry && !s.error)))
const idOf = (s: Scene) => s.use ?? s.id

type State = 'notAsked' | 'asking' | 'granted' | 'denied'
const permissions = computed(() => {
  const access = status.value?.location.access ?? 'notAsked'
  const location: State = !overview.value?.settings.followsLocation ? 'notAsked' : access === 'notAsked' ? 'asking' : access
  const login: State = overview.value?.startsWithSystem ? 'granted' : 'notAsked'
  return [
    { id: 'location', icon: '\ue707', state: location, title: t('Localização'), text: t('Céu e clima da sua cidade; perfil por Wi-Fi.'), allow: followLocation },
    { id: 'login', icon: '\ue7e8', state: login, title: t('Abrir ao iniciar sessão'), text: t('A mesa já pronta quando você liga o computador.'), allow: startAtLogin },
  ]
})
const missing = computed(() => permissions.value.filter((p) => p.state === 'notAsked'))

async function change(edit: (settings: Settings) => void) {
  const { settings, editing } = await readSettings()
  edit(settings)
  overview.value = await saveSettings(settings, editing)
}
const followLocation = () => change((settings) => (settings.followsLocation = true))
async function startAtLogin() {
  overview.value!.startsWithSystem = await startWithSystem(true)
}
async function allowAll() {
  for (const permission of missing.value) await permission.allow()
}

/** Um pedido por vez, com o erro à vista. */
async function run(work: () => Promise<unknown>) {
  if (busy.value) return
  busy.value = true
  message.value = ''
  try {
    await work()
  } catch (error) {
    message.value = String(error)
  } finally {
    busy.value = false
  }
}

async function showBackup(next: Promise<BackupView>) {
  backup.value = await next
  const { phase } = backup.value
  if (phase.kind === 'choose') wanted.value = filled(phase.sections)
  if (phase.kind === 'done') {
    // O idioma e a cena podem ser outros.
    await followLanguage()
    overview.value = await readSettings()
  }
}
function unlock() {
  const typed = password.value
  password.value = ''
  return showBackup(unlockBackup(typed))
}

/** Último passo: baixa a cena ou o tema escolhido, se preciso, usa e fecha. Depois de restaurar, vale a que veio no backup. */
async function finish() {
  const chosen = choices.value.find((s) => idOf(s) === scene.value)
  const theme = themes.value.find((card) => THEME + card.key === scene.value)
  if (phase.value !== 'done' && theme) {
    const { missing } = await useTheme(theme.key, [])
    if (missing.length) {
      // Já está em uso: o próximo clique só fecha.
      overview.value = await readSettings()
      scene.value = overview.value.wallpaperId
      message.value = t('Ficou de fora, por não estar neste computador nem na Galeria: %@.').replace('%@', missing.join(', '))
      return
    }
  }
  if (phase.value !== 'done' && chosen && scene.value !== overview.value!.wallpaperId) {
    if (!chosen.use) {
      try {
        await installWallpaper(chosen.id, false)
      } catch (error) {
        throw t('Não foi possível instalar {name}: {error}', { name: nameOf(chosen), error: String(error) })
      }
    }
    await change((settings) => (settings.page.wallpaperId = idOf(chosen)))
  }
  if (phase.value === 'done') await closeBackup()
  await closeWindow()
}

const primary = computed(() => {
  if (busy.value) return { title: t('Aguarde…'), ready: false }
  if (restoring.value) {
    if (phase.value === 'password') return { title: t('Abrir backup'), ready: !!password.value, act: unlock }
    if (phase.value === 'choose') return { title: t('Restaurar'), ready: wanted.value.length > 0, act: () => showBackup(restoreBackup(wanted.value)) }
    if (phase.value === 'failed') return { title: t('Escolher outro…'), ready: true, act: async () => (await closeBackup(), showBackup(chooseBackup())) }
  }
  if (name.value === 'scene') return { title: t('Usar o DeskWeb'), ready: true, act: finish }
  return { title: t(step.value === 0 ? 'Começar' : 'Continuar'), ready: true }
})
const advance = ref<HTMLButtonElement>()
/** Enter segue em frente em todas as etapas. */
watch([step, overview], () => advance.value?.focus(), { flush: 'post' })
function next() {
  const { ready, act } = primary.value
  if (!ready) return
  if (act) void run(act)
  else step.value++
}
function back() {
  password.value = message.value = ''
  if (restoring.value) void run(() => showBackup(closeBackup()))
  else step.value--
}

// A resposta da pessoa ao pedido do Windows chega por fora.
let timer = 0
watch(name, (now) => {
  clearInterval(timer)
  if (now === 'permissions') timer = window.setInterval(async () => (status.value = await readStatus()), 1000)
})
onBeforeUnmount(() => clearInterval(timer))
onMounted(async () => {
  await followLanguage()
  const [settings, , view] = await Promise.all([readSettings(), showBackup(readBackup()), readWallpapers(), readStatus().then((s) => (status.value = s))])
  scenes.value = view.items
  // Temas escondidos até serem refeitos (HIDDEN em panes.ts).
  // themes.value = (await readThemes()).builtIn
  scene.value = settings.wallpaperId
  overview.value = settings
})
</script>

<template>
  <form v-if="overview" class="intro" :class="name" @submit.prevent="next">
    <IntroSky :step="step" />
    <main>
      <div class="page">
        <template v-if="name === 'welcome'">
          <img :src="'icon.png'" alt="" width="88" height="88" />
          <h1>{{ t('Bem-vindo ao DeskWeb') }}</h1>
          <p>{{ t('Papéis de parede vivos e widgets direto na sua mesa. Em um minuto você deixa tudo do seu jeito.') }}</p>
          <p class="hint">{{ t('Nada é obrigatório: dá para pular qualquer passo e voltar a ele em Ajustes.') }}</p>
        </template>

        <template v-else-if="name === 'features' || name === 'interaction'">
          <template v-if="name === 'features'">
            <h1>{{ t('O que ele faz') }}</h1>
            <p>{{ t('Tudo roda no seu computador e fica atrás das janelas, sem atrapalhar.') }}</p>
          </template>
          <template v-else>
            <h1>{{ t('Modo interação') }}</h1>
            <p>{{ t('No dia a dia a mesa fica ao fundo e não recebe cliques. No modo interação ela vem para a frente e responde ao mouse e ao teclado.') }}</p>
            <div class="shortcut">
              <kbd v-for="key in keys" :key="key">{{ key }}</kbd>
              <span>{{ t('Liga e desliga em qualquer app. Também está no menu da bandeja.') }}</span>
            </div>
          </template>
          <ul>
            <li v-for="item in name === 'features' ? FEATURES : INTERACTION" :key="item.title">
              <span class="icon" aria-hidden="true">{{ item.icon }}</span>
              <span><strong>{{ t(item.title) }}</strong><small>{{ t(item.text) }}</small></span>
            </li>
          </ul>
        </template>

        <template v-else-if="name === 'permissions'">
          <header>
            <h1>{{ t('Permissões') }}</h1>
            <button v-if="missing.length" type="button" class="link" @click="run(allowAll)">{{ t('Permitir todas') }}</button>
          </header>
          <p>{{ t('As duas são opcionais. O Windows só pergunta quando você clica em Permitir.') }}</p>
          <ul>
            <li v-for="p in permissions" :key="p.id" :data-permission="p.id">
              <span class="icon" aria-hidden="true">{{ p.icon }}</span>
              <span><strong>{{ p.title }}</strong><small>{{ p.text }}</small></span>
              <span v-if="p.state === 'granted'" class="granted"><span class="icon" aria-hidden="true">&#xe73e;</span> {{ t('Permitido') }}</span>
              <small v-else-if="p.state === 'asking'" role="status">{{ t('Aguarde…') }}</small>
              <button v-else-if="p.state === 'denied'" type="button" @click="openPlace('location')">{{ t('Abrir Configurações do Windows') }}</button>
              <button v-else type="button" class="allow" :aria-label="t('Permitir {name}', { name: p.title })" @click="run(p.allow)">{{ t('Permitir') }}</button>
            </li>
          </ul>
          <p class="hint">{{ t('A posição só vai para a Open-Meteo, que informa o clima. Para mudar depois: opções do papel de parede e Geral e Sobre.') }}</p>
        </template>

        <IntroRestore v-else-if="restoring" v-model:password="password" v-model:wanted="wanted" :view="backup!" />

        <template v-else>
          <h1>{{ t('Tudo pronto') }}</h1>
          <p>{{ t('O DeskWeb fica na bandeja, perto do relógio: por lá você troca de cena e de perfil e abre os Ajustes.') }}</p>
          <ul>
            <li class="offer">
              <span class="icon" aria-hidden="true">&#xe7b8;</span>
              <span><strong>{{ t('Já tem um backup?') }}</strong><small>{{ t('Traga sua mesa e suas contas agora.') }}</small></span>
              <button type="button" class="allow" :disabled="busy" @click="run(() => showBackup(chooseBackup()))">{{ t('Restaurar…') }}</button>
            </li>
          </ul>
          <header class="choose"><strong>{{ t('Ou comece por um tema ou uma cena') }}</strong><small>{{ t('Dá para trocar a qualquer hora') }}</small></header>
          <div class="scenes">
            <button v-for="card in themes" :key="card.key ?? ''" type="button" :aria-pressed="scene === THEME + card.key" @click="scene = THEME + card.key" @keydown.enter.prevent="next">
              <ThemePreview :theme="card" />
              <strong>{{ t('Tema %@').replace('%@', card.name) }}</strong>
            </button>
            <button v-for="s in choices" :key="s.id" type="button" :title="nameOf(s)" :aria-pressed="idOf(s) === scene" @click="scene = idOf(s)" @keydown.enter.prevent="next">
              <ScenePreview :url="previewOf(s)" />
              <strong>{{ nameOf(s) }}</strong>
            </button>
          </div>
        </template>
      </div>
      <p v-if="message" class="error" role="alert">{{ message }}</p>
      <footer>
        <span class="dots" role="img" :aria-label="t('Passo {step} de {total}', { step: step + 1, total: STEPS.length })">
          <span v-for="(_, i) in STEPS" :key="i" :class="{ on: i === step }" />
        </span>
        <button v-if="step === 0" type="button" class="link" @click="step = STEPS.length - 1">{{ t('Pular apresentação') }}</button>
        <button v-else-if="restoring && phase === 'done'" type="button" class="link" @click="step = STEPS.indexOf('permissions')">{{ t('Rever permissões') }}</button>
        <button v-else type="button" class="link" :disabled="busy" @click="back">{{ t('Voltar') }}</button>
        <button ref="advance" type="submit" class="primary" :disabled="!primary.ready">{{ primary.title }}</button>
      </footer>
    </main>
  </form>
</template>

<style scoped>
/* Sempre escura, com as cores do Mac (OnboardingPalette). */
.intro {
  --bg: #16181d; --card: #1d2026; --line: #3a3e4a; --text: #f2f0ec; --dim: #b9b6b0; --hover: #262a32; --accent: #f6b35e; --on-accent: #16181d; --good: #8fd19e;
  display: grid; grid-template-columns: 320px 1fr; height: 100vh; background: var(--bg); color: var(--text); accent-color: var(--accent); color-scheme: dark;
}
.permissions { grid-template-columns: 280px 1fr; }
main { padding: 44px 56px 28px; }
.permissions main { padding-inline: 40px; }
.page { flex: 1; min-height: 0; display: flex; flex-direction: column; }
.page :deep(h1) { padding: 0; font-size: 28px; font-weight: 700; }
.page :deep(p) { margin: 8px 0 0; color: var(--dim); overflow-wrap: anywhere; }
.welcome h1 { margin-top: 28px; font-size: 34px; }
.welcome p { max-width: 400px; margin-top: 14px; font-size: 16px; }
.page p.hint { margin-top: 16px; font-size: 13px; opacity: 0.8; }
ul { display: grid; gap: 8px; margin: 18px 0 0; padding: 0; list-style: none; }
li { display: flex; align-items: center; gap: 14px; padding: 10px 16px; border-radius: 12px; background: var(--card); }
li > .icon { width: 24px; color: var(--accent); font-size: 18px; text-align: center; }
li > .icon + span { flex: 1; }
li small { font-size: 13px; }
.offer { border: 1px solid var(--line); }
.shortcut { display: flex; align-items: center; gap: 5px; margin-top: 18px; color: var(--dim); font-size: 13px; }
.shortcut span { margin-left: 9px; }
kbd { min-width: 36px; padding: 7px 9px; border: 1px solid var(--line); border-radius: 8px; background: var(--card); color: var(--text); font: inherit; font-weight: 600; text-align: center; }
header { display: flex; align-items: baseline; justify-content: space-between; }
.choose { margin-top: 16px; }
.allow { border-color: var(--accent); background: none; color: var(--accent); font-weight: 600; }
.granted { color: var(--good); font-weight: 600; }
.link { border-color: transparent; background: none; color: var(--dim); }
header .link { padding-right: 0; color: var(--accent); font-weight: 600; }
.scenes { flex: 1; min-height: 0; display: grid; grid-template-columns: repeat(4, 1fr); align-content: start; gap: 8px; margin: 10px 0 14px; overflow-y: auto; }
.scenes button { min-width: 0; padding: 4px 4px 6px; border: 2px solid transparent; border-radius: 10px; background: var(--card); text-align: left; }
.scenes button[aria-pressed='true'] { border-color: var(--accent); }
.scenes :deep(.scene) { border-radius: 6px; }
.scenes strong { display: block; margin: 6px 2px 0; overflow: hidden; font-size: 12px; text-overflow: ellipsis; }
.error { margin: 8px 0; color: var(--accent); }
main > footer { gap: 12px; padding: 16px 0 0; border: 0; }
main > footer .dots { flex: 1; display: flex; gap: 6px; }
.dots span { flex: none; width: 6px; height: 6px; border-radius: 3px; background: var(--line); transition: width 0.2s; }
.dots .on { width: 18px; background: var(--accent); }
footer .primary { padding: 9px 22px; border-radius: 10px; font-weight: 600; }
</style>
