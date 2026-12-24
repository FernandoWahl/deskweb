// Conversa com o app do Windows (desktop/src/settings_window.rs).
import type { WallpaperManifest } from '../compiler/wallpaper-manifest'
import type { DeskFormat, SystemSnapshot } from '../deskweb/types'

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

/** O arquivo de ajustes: `page` tem os mesmos campos do Mac; aqui só os que esta janela edita. */
export interface Settings {
  enabled: boolean
  page: { opacity: number; wallpaperId?: string; wallpaperOptions?: OptionValues; formats: Formats; energy: Energy }
  metrics: { interval: number; groups: string[] }
}

export interface Wallpaper {
  id: string
  manifest: WallpaperManifest
}

export interface Overview {
  version: string
  settings: Settings
  /** O que está na tela, mesmo sem a pessoa ter escolhido. */
  wallpaperId: string
  format: DeskFormat
  /** Os formatos com tudo em "igual ao sistema". */
  systemFormat: DeskFormat
  startsWithSystem: boolean
  wallpapers: Wallpaper[]
}

export interface Status {
  enabled: boolean
  reason: { title: string; detail: string } | null
  system: SystemSnapshot
}

export interface City {
  label: string
  name: string
  latitude: number
  longitude: number
}

type Invoke = <T>(command: string, args?: Record<string, unknown>) => Promise<T>

const invoke: Invoke = (command, args) =>
  (window as unknown as { __TAURI__: { core: { invoke: Invoke } } }).__TAURI__.core.invoke(command, args)

export const readSettings = () => invoke<Overview>('read_settings')
export const saveSettings = (settings: Settings) => invoke<Overview>('save_settings', { settings })
export const readStatus = () => invoke<Status>('read_status')
export const previewFormat = (formats: Formats) => invoke<DeskFormat>('preview_format', { formats })
export const setPaused = (paused: boolean) => invoke<Status>('set_paused', { paused })
export const startWithSystem = (on: boolean) => invoke<boolean>('start_with_system', { on })
export const findCity = (name: string) => invoke<City[]>('find_city', { name })
export const openPlace = (place: 'log' | 'author' | 'repository') => invoke<void>('open_place', { place })
