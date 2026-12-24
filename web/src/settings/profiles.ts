// Perfis (desktop/src/profiles.rs): o que a tela mostra e o que cada ícone e cor quer dizer.
import { createFormatter } from '../i18n/format'
import { t } from '../i18n/messages'

export interface Meeting {
  action: 'none' | 'calm' | 'switchProfile' | 'pause'
  targetProfile?: string
  calendars: string[]
}

export interface Profile {
  id: string
  name: string
  symbol: string
  color: string
  defaultURL?: string
  urls: Record<string, string>
  page: { wallpaperId?: string }
  /** Por tela. */
  widgets: Record<string, { widgets?: unknown[] }>
  meeting: Meeting
}

export interface WifiRule {
  id: string
  ssid: string
  profileID: string
}

export interface TimeRule {
  id: string
  profileID: string
  /** 1 = domingo … 7 = sábado */
  weekdays: number[]
  /** Minutos desde 00:00. */
  start: number
  end: number
  skipHolidays: boolean
}

export interface Schedule {
  enabled: boolean
  wifiRules: WifiRule[]
  rules: TimeRule[]
  fallbackProfile: string
  holidayCalendar?: string
}

export interface ProfilesView {
  profiles: Profile[]
  active: string
  schedule: Schedule
  overlaps: { loser: string; winner: string }[]
  /** Por que o ativo é o ativo; `until` em ms. */
  reason: { kind: 'manual' | 'fallback' | 'wifi' | 'rule' | 'meeting'; ssid?: string; until?: number }
  /** Há uma escolha da pessoa por cima das regras. */
  chosen: boolean
  /** Nomes dos calendários de Monitoramento › Agenda. */
  calendars: string[]
  wifi: { name?: string | null; denied?: boolean }
}

/** Códigos na fonte Segoe Fluent Icons. */
export const SYMBOLS: Record<string, string> = {
  star: '\uE735', briefcase: '\uE821', house: '\uE80F', moon: '\uE708', book: '\uE82D', gamecontroller: '\uE7FC', airplane: '\uE709', heart: '\uEB52',
}
export const COLORS: Record<string, string> = {
  blue: '#0a78d6', green: '#2e8b45', orange: '#d9730d', red: '#d13438', purple: '#8a4fc8', pink: '#cf4390', teal: '#218a8a', gray: '#737373',
}

export const isDefault = (profile: Profile) => profile.id === 'default'
/** O Padrão tem o nome traduzido até a pessoa renomear. */
export const nameOf = (profile?: Profile) => (profile && isDefault(profile) && profile.name === 'Padrão' ? t('Padrão') : (profile?.name ?? ''))
export const widgetCount = (profile: Profile) => Object.values(profile.widgets).reduce((sum, layer) => sum + (layer.widgets?.length ?? 0), 0)
export const urlCount = (profile: Profile) => Object.keys(profile.urls).length + (profile.defaultURL ? 1 : 0)

/** 570 → "09:30", o formato do campo de hora. */
export const clock = (minutes: number) => [Math.floor(minutes / 60) % 24, minutes % 60].map((n) => String(n).padStart(2, '0')).join(':')
export const minutesOf = (text: string) => {
  const [hour, minute] = text.split(':').map(Number)
  return hour! * 60 + minute!
}

/** Dias da semana a partir do primeiro da pessoa: número da regra e letra. */
export function weekdays(locale: string, first: number) {
  const letter = new Intl.DateTimeFormat(locale, { weekday: 'narrow', timeZone: 'UTC' })
  const name = new Intl.DateTimeFormat(locale, { weekday: 'long', timeZone: 'UTC' })
  return Array.from({ length: 7 }, (_, i) => {
    const day = ((first - 1 + i) % 7) + 1
    const date = new Date(Date.UTC(2023, 0, day)) // 1º/1/2023 foi um domingo
    return { day, letter: letter.format(date), name: name.format(date) }
  })
}

export function whyText(view: ProfilesView): string {
  const name = nameOf(view.profiles.find((p) => p.id === view.active))
  const { kind, ssid = '', until = 0 } = view.reason
  const time = createFormatter().time(new Date(until))
  switch (kind) {
    case 'manual': return view.chosen ? t('Agora: “{name}”, escolhido por você.', { name }) : ''
    case 'fallback': return t('Agora: “{name}”, fora das regras.', { name })
    case 'wifi': return t('Agora: “{name}”, pelo Wi-Fi {ssid}.', { name, ssid })
    case 'rule': return t('Agora: “{name}”, por regra até {time}.', { name, time })
    case 'meeting': return t('Agora: “{name}”, em reunião até {time}.', { name, time })
  }
}
