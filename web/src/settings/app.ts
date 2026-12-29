// Conversa com o app do Windows (desktop/src/settings_window.rs).
import { readRecords, replaceRecords, type Records } from './records'
import type { WallpaperManifest } from '../compiler/wallpaper-manifest'
import type { AgentSession, DeskFormat, InboxCard, NowPlaying, SystemSnapshot } from '../deskweb/types'

import type { ScreenLayer, Values, WidgetOptionsView, WidgetsView } from './widgets'
import type { Account, AccountRow } from './accounts'
import type { BulkResult, GalleryView, WidgetTemplate } from './gallery'
import type { Meeting, ProfilesView, Schedule } from './profiles'
import type { ScenesView } from './scenes'

export type OptionValues = Record<string, unknown>

export interface Formats {
  language: string
  region?: string | null
  date: string
  hour: string
  temperature: string
  firstWeekday?: number | null
}

export interface Energy {
  pauseWhenCovered: boolean
  battery: string
  pauseOnLowPower: boolean
  motion: string
  batteryMotion: string
}

export interface LockScreenSettings {
  enabled: boolean
  /** Minutos entre as fotos. */
  interval: number
  refreshOnLock: boolean
}

export interface LockScreenStatus {
  /** Hora da última foto (ms). */
  updated: number | null
  working: boolean
  error: string | null
}

/** O arquivo de ajustes: `page` tem os mesmos campos do Mac; aqui só os que esta janela edita. */
export interface Settings {
  enabled: boolean
  page: { opacity: number; widgetOpacity: number; wallpaperId?: string; wallpaperOptions?: OptionValues; formats: Formats; energy: Energy; lockScreen: LockScreenSettings }
  metrics: { interval: number; groups: string[]; nowPlaying: boolean; calendar: boolean }
  /** Usada por toda tela sem URL própria; sem ela, a página padrão. */
  defaultURL: string | null
  /** URL própria, pelo id da tela. */
  urls: Record<string, string>
  /** Nome de cada tela já vista, pelo id. */
  screens: Record<string, string>
  /** O que cada tela mostra neste perfil. Sem escolha: a URL dela, senão a padrão, senão o papel de parede. */
  contents: Record<string, { kind: ContentKind; media: string[] }>
  /** Perfil fixo de cada tela (as outras seguem o ativo) e apelido dela, iguais em todos os perfis. */
  screenProfiles: Record<string, string>
  screenAliases: Record<string, string>
  followsLocation: boolean
}

/** `media`: fotos e vídeos só daquela tela. `none`: o DeskWeb não aparece nela. */
export type ContentKind = 'wallpaper' | 'media' | 'site' | 'none'

export interface Screen {
  id: string
  name: string
  /** 1 = principal */
  index: number
  /** Posição na mesa, em pixels. */
  frame?: { x: number; y: number; width: number; height: number } | null
}

export interface Wallpaper {
  id: string
  manifest: WallpaperManifest
}

export interface Overview {
  version: string
  /** Os do perfil que está sendo editado (`editing`). */
  settings: Settings
  editing: string
  profiles: ProfilesView
  /** O que está na tela, mesmo sem a pessoa ter escolhido. */
  wallpaperId: string
  format: DeskFormat
  /** Os formatos com tudo em "igual ao sistema". */
  systemFormat: DeskFormat
  startsWithSystem: boolean
  /** Modo interação sempre ligado: vale na hora, fora do Salvar. */
  interactionPinned: boolean
  shortcuts: { interactive: string; settings: string }
  wallpapers: Wallpaper[]
  connected: Screen[]
}

export interface Status {
  enabled: boolean
  reason: { title: string; detail: string } | null
  system: SystemSnapshot
  location: { access: 'notAsked' | 'granted' | 'denied'; place: { city: string | null } | null }
  /** `error`: o Windows não deixou ler. */
  nowPlaying: { latest?: NowPlaying | null; error?: string }
}

export interface City {
  label: string
  name: string
  latitude: number
  longitude: number
}

export interface Updates {
  automatic: boolean
  state: 'idle' | 'checking' | 'upToDate' | 'available' | 'failed'
  /** Hora da consulta (ms), versão nova ou o erro, conforme `state`. */
  detail: number | string | null
}

export interface AgentSettings {
  enabled: boolean
  port: number
  token: string
  forgetAfterMinutes: number
  allowCards: boolean
  allowWidgets: boolean
  allowScreens: boolean
  projects: AgentProject[]
}

/** O que a pessoa escolheu para um projeto. */
export interface AgentProject {
  /** A pasta, ou o nome do projeto quando a sessão não manda a pasta. */
  path: string
  alias: string
  pinned: boolean
  muted: boolean
}

export interface AgentsView {
  settings: AgentSettings
  status: { running: boolean; error?: string }
  /** Por agente; `outdated`: conectado por uma versão antiga, faltam eventos. */
  hooks: Record<string, 'off' | 'outdated' | 'connected'>
  sessions: AgentSession[]
  cards: InboxCard[]
}

/** Itens de cada parte guardada; nulo nos ajustes, que não se contam. */
export type BackupCounts = Record<string, number | null>

export interface AutoBackup {
  enabled: boolean
  folder: string
  /** Minutos desde a meia-noite. */
  time: number
  /** Quantos ficam na pasta. */
  keep: number
  /** Segundos desde 1970. */
  last: number | null
  error: string | null
}

export interface BackupView {
  auto: AutoBackup
  /** O que há neste computador para guardar. */
  available: BackupCounts
  canUndo: boolean
  /** Nome do arquivo aberto. */
  file: string
  /** Só depois de restaurar ou desfazer: os registros dos widgets, que esta página grava. */
  records?: Records | null
  phase:
    | { kind: 'idle' }
    | { kind: 'done' }
    | { kind: 'password'; wrong: boolean }
    | { kind: 'choose'; sections: BackupCounts; createdAt: string; appVersion: string }
    | { kind: 'failed'; message: string }
}

type Invoke = <T>(command: string, args?: Record<string, unknown>) => Promise<T>

const invoke: Invoke = (command, args) =>
  (window as unknown as { __TAURI__: { core: { invoke: Invoke } } }).__TAURI__.core.invoke(command, args)

/** De um perfil; sem `profile`, do ativo. */
export const readSettings = (profile?: string) => invoke<Overview>('read_settings', { profile })
export const saveSettings = (settings: Settings, profile: string) => invoke<Overview>('save_settings', { settings, profile })
export const readProfiles = () => invoke<ProfilesView>('read_profiles')
export const activateProfile = (id: string) => invoke<ProfilesView>('activate_profile', { id })
export const createProfile = (profile: { name: string; symbol: string; color: string; source?: string; activate: boolean }) =>
  invoke<[id: string, view: ProfilesView]>('create_profile', profile)
export const updateProfile = (id: string, change: { name?: string; symbol?: string; color?: string; meeting?: Meeting }) =>
  invoke<ProfilesView>('update_profile', { id, ...change })
export const deleteProfile = (id: string) => invoke<ProfilesView>('delete_profile', { id })
export const saveSchedule = (schedule: Schedule) => invoke<ProfilesView>('save_schedule', { schedule })
export const readStatus = () => invoke<Status>('read_status')
export const previewFormat = (formats: Formats) => invoke<DeskFormat>('preview_format', { formats })
export const setPaused = (paused: boolean) => invoke<Status>('set_paused', { paused })
export const startWithSystem = (on: boolean) => invoke<boolean>('start_with_system', { on })
export const pinInteraction = (on: boolean) => invoke<boolean>('pin_interaction', { on })
export const checkUrl = (text: string) => invoke<boolean>('check_url', { text })
export const identifyScreens = () => invoke<void>('identify_screens')
export const reloadScreen = (id: string) => invoke<void>('reload_screen', { id })
export const findCity = (name: string) => invoke<City[]>('find_city', { name })
export const openPlace = (place: 'log' | 'location' | 'author' | 'repository') => invoke<void>('open_place', { place })
export const readUpdates = () => invoke<Updates>('read_updates')
export const checkUpdates = () => invoke<Updates>('check_updates')
export const setAutomaticUpdates = (on: boolean) => invoke<boolean>('set_automatic_updates', { on })
export const installUpdate = () => invoke<void>('install_update')
export const openRelease = () => invoke<void>('open_release')
export const readNews = () => invoke<{ version: string; notes: string }>('read_news')
export const openNewsPage = () => invoke<void>('open_release')
export const readLockScreen = () => invoke<LockScreenStatus>('read_lock_screen')
export const refreshLockScreen = () => invoke<void>('refresh_lock_screen')
export const readAgents = () => invoke<AgentsView>('read_agents')
export const saveAgents = (settings: AgentSettings) => invoke<AgentsView>('save_agents', { settings })
export const newAgentToken = () => invoke<AgentsView>('new_agent_token')
export const setAgentHooks = (agent: string, on: boolean) => invoke<AgentsView>('set_agent_hooks', { agent, on })
export const editAgentProject = (session: string, change: Partial<Omit<AgentProject, 'path'>>) => invoke<AgentsView>('edit_agent_project', { session, change })
export const muteAgentSession = (session: string, muted: boolean) => invoke<AgentsView>('mute_agent_session', { session, muted })
export const forgetAgents = () => invoke<AgentsView>('forget_agents')
export const removeCards = (id?: string) => invoke<AgentsView>('remove_cards', { id })
/** Os registros dos widgets ficam no armazenamento da página, que o app não alcança: quem conta e grava é aqui. */
async function backupView(command: string, args?: Record<string, unknown>) {
  const view = await invoke<BackupView>(command, args)
  if (view.records) {
    try {
      replaceRecords(view.records)
    } catch (error) {
      if (command === 'restore_backup') await invoke('undo_restore') // o resto também volta
      throw error
    }
  }
  view.available.records = Object.keys(readRecords()).length
  return view
}
export const readBackup = () => backupView('read_backup')
/** Devolve o caminho do arquivo, ou nada se a pessoa cancelar. */
export const createBackup = (sections: string[], password: string) => invoke<string | null>('create_backup', { sections, password, records: readRecords() })
export const showBackup = (path: string) => invoke<void>('show_backup', { path })
export const chooseBackup = () => backupView('choose_backup')
export const unlockBackup = (password: string) => backupView('unlock_backup', { password })
export const restoreBackup = (sections: string[]) => backupView('restore_backup', { sections, records: readRecords() })
export const undoRestore = () => backupView('undo_restore')
export const deleteUndo = () => backupView('delete_undo')
export const saveAutoBackup = ({ enabled, time, keep }: AutoBackup) => backupView('save_auto_backup', { enabled, time, keep })
export const chooseAutoFolder = () => backupView('choose_auto_folder')
export const closeBackup = () => backupView('close_backup')
/** Sem `profile`, os do ativo. */
export const readWidgets = (profile?: string) => invoke<WidgetsView>('read_widgets', { profile })
/** Um widget posto numa tela. */
export interface WidgetPlace extends Record<string, unknown> {
  instance: string
  screen: string
  profile?: string
}
/** O id é nulo quando não há espaço livre. */
export const addWidget = (place: { widget: string; screen: string; profile?: string }) => invoke<[id: string | null, view: WidgetsView]>('add_widget', place)
export const removeWidget = (place: WidgetPlace) => invoke<WidgetsView>('remove_widget', place)
export const setGrid = (args: { screen: string; choice: { [K in keyof ScreenLayer]: ScreenLayer[K] | null }; profile?: string }) => invoke<WidgetsView>('set_grid', args)
export const editWidgets = (on: boolean) => invoke<void>('edit_widgets', { on })
export const setDesktopIcons = (on: boolean, profile?: string) => invoke<WidgetsView>('set_desktop_icons', { on, profile })
export const readWidgetOptions = (place: WidgetPlace) => invoke<WidgetOptionsView | null>('read_widget_options', place)
export const setWidgetOptions = (args: WidgetPlace & { options: Values }) => invoke<void>('set_widget_options', args)
/** Na janela própria, por cima da mesa. */
export const openWidgetOptions = (place: WidgetPlace) => invoke<void>('open_widget_options', place)
export const openWidgetFile = (id: string) => invoke<void>('open_widget_file', { id })
export const showWidgetFile = (id: string) => invoke<void>('show_widget_file', { id })
export const openWidgetsFolder = () => invoke<void>('open_widgets_folder')
/** Vai para a Lixeira e sai das telas. */
export const deleteWidget = (id: string) => invoke<void>('delete_widget', { id })
export const readWallpapers = () => invoke<ScenesView>('read_wallpapers')
export const refreshWallpapers = () => invoke<void>('refresh_wallpapers')
export const installWallpaper = (id: string, keepCopy: boolean) => invoke<void>('install_wallpaper', { id, keepCopy })
export const skipWallpaperUpdate = (id: string) => invoke<void>('skip_wallpaper_update', { id })
export const setWallpaperUpdates = (on: boolean) => invoke<void>('set_wallpaper_updates', { on })
/** Vai para a Lixeira. O que vem com o app volta à versão dele. */
export const removeWallpaper = (file: string) => invoke<void>('remove_wallpaper', { file })
export const showWallpaperFile = (file: string) => invoke<void>('show_wallpaper_file', { file })
export interface ThemeCard {
  /** Nulo: aberto e ainda não guardado. */
  key: string | null
  name: string
  author: string
  contents: string[]
  /** Posição dos widgets, em quadros. */
  blocks: { x: number; y: number; w: number; h: number }[]
  /** Código que não é da Galeria nem está neste computador. */
  unknown: { name: string; source: string }[]
  preview: string | null
  /** Tem widget que precisa de uma conta do GitHub. */
  github: boolean
  active: boolean
}
export interface ThemesView {
  builtIn: ThemeCard[]
  received: ThemeCard[]
  open: ThemeCard | null
  error: string | null
  /** Nome do perfil em uso. */
  profile: string | null
}
export interface ThemeUsed {
  missing: string[]
  previous: { id: string; name: string } | null
}
export interface ShareView {
  contents: string[]
  own: string[]
  media: number
}
export const readThemes = () => invoke<ThemesView>('read_themes')
export const chooseTheme = () => invoke<void>('choose_theme')
export const closeTheme = () => invoke<void>('close_theme')
export const keepTheme = () => invoke<void>('keep_theme')
export const deleteTheme = (key: string) => invoke<void>('delete_theme', { key })
export const useTheme = (key: string | null, accepted: string[]) => invoke<ThemeUsed>('use_theme', { key, accepted })
export const previewShare = () => invoke<ShareView>('preview_share')
export const shareTheme = (name: string, author: string, media: boolean) => invoke<string | null>('share_theme', { name, author, media })

export interface MediaItem {
  path: string
  name: string
  url: string
  video: boolean
  folder: boolean
  /** Fotos e vídeos dentro da pasta. */
  count: number
  missing: boolean
}
export const readMedia = (paths: string[]) => invoke<MediaItem[]>('read_media', { paths })
export const chooseMedia = (folder: boolean) => invoke<string[]>('choose_media', { folder })
export const openWallpapersFolder = () => invoke<void>('open_wallpapers_folder')
export const openWallpaperSource = (id: string) => invoke<void>('open_wallpaper_source', { id })
export const readGallery = () => invoke<GalleryView>('read_gallery')
export const refreshGallery = () => invoke<void>('refresh_gallery')
export const installWidget = (id: string, keepCopy: boolean) => invoke<void>('install_widget', { id, keepCopy })
export const skipWidgetUpdate = (id: string) => invoke<void>('skip_widget_update', { id })
/** Só responde no fim. */
export const installMissingWidgets = () => invoke<BulkResult | null>('install_missing_widgets')
export const cancelMissingWidgets = () => invoke<void>('cancel_missing_widgets')
export const openGallerySource = (id: string) => invoke<void>('open_gallery_source', { id })
export const readWidgetTemplates = () => invoke<WidgetTemplate[]>('read_widget_templates')
export const planWidgetFile = (name: string) => invoke<string>('plan_widget_file', { name })
export const createWidget = (args: { from: string; name: string; open: boolean }) => invoke<string>('create_widget', args)
/** O escolhido aparece em `GalleryView.import`. */
export const chooseWidgetFile = () => invoke<void>('choose_widget_file')
export const finishImport = (accept: boolean) => invoke<string | null>('finish_import', { accept })
export const exportWidget = (id: string) => invoke<string | null>('export_widget', { id })
export const readAccounts = () => invoke<AccountRow[]>('read_accounts')
/** Com a chave inteira, para editar ou testar. */
export const readAccount = (id: string) => invoke<Account | null>('read_account', { id })
export const saveAccount = (account: Account) => invoke<void>('save_account', { account })
export const removeAccount = (id: string) => invoke<void>('remove_account', { id })
/** Devolve o dono da chave, se o serviço disser. */
export const testAccount = (account: Account) => invoke<string | null>('test_account', { account })
/** Um calendário publicado em um endereço .ics. Sem id, é novo. */
export interface CalendarSource {
  id: string
  name: string
  url: string
  color: string
}
export interface CalendarRow {
  source: CalendarSource
  /** Nulo enquanto não foi lido. */
  events: number | null
  problem: string | null
}
export const readCalendars = () => invoke<CalendarRow[]>('read_calendars')
/** Lê o endereço antes de guardar. */
export const saveCalendar = (calendar: CalendarSource) => invoke<void>('save_calendar', { calendar })
export const removeCalendar = (id: string) => invoke<void>('remove_calendar', { id })
export const fitWindow = (height: number) => invoke<void>('fit_window', { height })
export const openSettingsAt = (pane: string) => invoke<void>('open_settings_at', { pane })
export const closeWindow = () => invoke<void>('close_window')
