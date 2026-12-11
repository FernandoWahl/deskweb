// Formatação conforme Ajustes › Idioma e formatos (window.deskweb.format). As páginas e os widgets usam isto
// em vez de 'pt-BR' fixo. Sem o app (navegador, testes), vale a URL (?deskweb_locale=...) ou pt-BR, 24 h, °C.
import { ref } from 'vue'
import type { DeskFormat } from '../deskweb/types'
import { LANGUAGES } from './locales'

export const DEFAULT_FORMAT: DeskFormat = {
  locale: 'pt-BR',
  language: 'pt',
  hourCycle: 'h23',
  temperatureUnit: 'celsius',
  windUnit: 'kmh',
  dateStyle: 'auto',
  firstWeekday: 1,
}

/** Da URL (`deskweb_locale`, `deskweb_lang`, `deskweb_hour`, `deskweb_temp`, `deskweb_date_style`, `deskweb_week_start`). */
export function formatFromSearch(search: string): DeskFormat {
  const p = new URLSearchParams(search)
  const locale = p.get('deskweb_locale') || DEFAULT_FORMAT.locale
  const lang = p.get('deskweb_lang') || locale.slice(0, 2).toLowerCase()
  const temp = p.get('deskweb_temp')
  const week = Number(p.get('deskweb_week_start'))
  return {
    locale,
    language: LANGUAGES.includes(lang) ? lang : 'en',
    hourCycle: p.get('deskweb_hour') === '12' ? 'h12' : 'h23',
    temperatureUnit: temp === 'f' ? 'fahrenheit' : 'celsius',
    windUnit: temp === 'f' ? 'mph' : 'kmh',
    dateStyle: p.get('deskweb_date_style') || 'auto',
    firstWeekday: week >= 1 && week <= 7 ? week : 1,
  }
}

/** O formato atual da página (reativo: quem usa num computed/template se atualiza ao mudar nos Ajustes). */
export const currentFormat = ref<DeskFormat>(typeof location === 'undefined' ? DEFAULT_FORMAT : formatFromSearch(location.search))

export function setFormat(format: DeskFormat | null | undefined) {
  if (!format) return
  const next = { ...DEFAULT_FORMAT, ...format }
  if (JSON.stringify(next) !== JSON.stringify(currentFormat.value)) currentFormat.value = next
}

/** Onde a data aparece: com estilo `auto`, cada lugar usa o seu. */
export type DatePlace = 'long' | 'short' | 'numeric'

export interface Formatter {
  readonly locale: string
  readonly language: string
  readonly hourCycle: string
  readonly temperatureUnit: string
  readonly windUnit: string
  readonly dateStyle: string
  readonly firstWeekday: number
  /** "14:32" ou "2:32 PM" */
  time(date: Date | number | string | null | undefined, options?: { seconds?: boolean }): string
  /** A hora sem o AM/PM e o AM/PM à parte (vazio em 24 h), para mostrar o período menor. */
  timeParts(date: Date | number | string | null | undefined): { time: string; period: string }
  /** Data no estilo escolhido; com `auto`, `place` decide (long: "quinta-feira, 11 de dezembro"). */
  date(date: Date | number | string | null | undefined, place?: DatePlace): string
  /** Converte de °C e formata: "23°" ou "73°"; com `unit`, "23 °C". */
  temperature(celsius: number | null | undefined, options?: { unit?: boolean }): string
  /** Converte de km/h: "12 km/h" ou "7 mph". */
  wind(kmh: number | null | undefined): string
  number(value: number, options?: Intl.NumberFormatOptions): string
}

function toDate(value: Date | number | string | null | undefined): Date | null {
  if (value === null || value === undefined || value === '') return null
  const date = value instanceof Date ? value : new Date(value)
  return Number.isNaN(date.getTime()) ? null : date
}

const DATE_STYLES: Record<string, Intl.DateTimeFormatOptions> = {
  short: { dateStyle: 'short' },
  medium: { dateStyle: 'medium' },
  long: { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' },
}
const AUTO: Record<DatePlace, Intl.DateTimeFormatOptions> = {
  long: { weekday: 'long', day: 'numeric', month: 'long' },
  short: { weekday: 'short', day: 'numeric', month: 'short' },
  numeric: { dateStyle: 'short' },
}

function iso(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

export function createFormatter(format: DeskFormat = currentFormat.value): Formatter {
  const f = { ...DEFAULT_FORMAT, ...format }
  const fahrenheit = f.temperatureUnit === 'fahrenheit'
  const safe = (run: () => string, fallback: () => string) => {
    try {
      return run()
    } catch {
      return fallback() // locale inválido vindo da URL
    }
  }
  return {
    ...f,
    time(value, options) {
      const date = toDate(value)
      if (!date) return '—'
      const opts: Intl.DateTimeFormatOptions = { hour: '2-digit', minute: '2-digit', hourCycle: f.hourCycle === 'h12' ? 'h12' : 'h23' }
      if (options?.seconds) opts.second = '2-digit'
      if (f.hourCycle === 'h12') opts.hour = 'numeric'
      return safe(() => date.toLocaleTimeString(f.locale, opts), () => date.toLocaleTimeString('pt-BR', opts))
    },
    timeParts(value) {
      const date = toDate(value)
      if (!date) return { time: '—', period: '' }
      const h12 = f.hourCycle === 'h12'
      const opts: Intl.DateTimeFormatOptions = { hour: h12 ? 'numeric' : '2-digit', minute: '2-digit', hourCycle: h12 ? 'h12' : 'h23' }
      let list: Intl.DateTimeFormatPart[]
      try {
        list = new Intl.DateTimeFormat(f.locale, opts).formatToParts(date)
      } catch {
        list = new Intl.DateTimeFormat('pt-BR', opts).formatToParts(date) // locale inválido vindo da URL
      }
      const period = list.filter((p) => p.type === 'dayPeriod').map((p) => p.value).join('')
      const time = list
        .filter((p) => p.type !== 'dayPeriod')
        .map((p) => p.value)
        .join('')
        .trim()
      return { time, period }
    },
    date(value, place = 'long') {
      const date = toDate(value)
      if (!date) return '—'
      if (f.dateStyle === 'iso') return iso(date)
      const opts = DATE_STYLES[f.dateStyle] ?? AUTO[place]
      return safe(() => date.toLocaleDateString(f.locale, opts), () => date.toLocaleDateString('pt-BR', opts))
    },
    temperature(celsius, options) {
      if (celsius === null || celsius === undefined || !Number.isFinite(celsius)) return '—'
      const value = Math.round(fahrenheit ? (celsius * 9) / 5 + 32 : celsius)
      return options?.unit ? `${value} ${fahrenheit ? '°F' : '°C'}` : `${value}°`
    },
    wind(kmh) {
      if (kmh === null || kmh === undefined || !Number.isFinite(kmh)) return '—'
      return f.windUnit === 'mph' ? `${Math.round(kmh / 1.609344)} mph` : `${Math.round(kmh)} km/h`
    },
    number(value, options) {
      return safe(() => value.toLocaleString(f.locale, options), () => value.toLocaleString('pt-BR', options))
    },
  }
}

/** Formatador do formato atual (reativo quando chamado dentro de computed/template). */
export function fmt(): Formatter {
  return createFormatter(currentFormat.value)
}
