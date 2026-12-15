import type { Location, SkyState } from './astro'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'

const MINUTE = 60_000
const DAY = 86_400_000

/** 18 min, 1h20, 6h46. */
export function formatSpan(ms: number): string {
  const total = Math.max(0, Math.round(ms / MINUTE))
  const hours = Math.floor(total / 60)
  const minutes = total % 60
  if (hours === 0) return `${minutes} min`
  return `${hours}h${String(minutes).padStart(2, '0')}`
}

export function formatClock(date: Date | null): string {
  if (!date) return '—'
  return fmt().time(date)
}

export function formatDate(date: Date): string {
  return fmt().date(date, 'long')
}

/** Aurora, Manhã, Meio-dia, Tarde, Pôr do sol, Noite. */
export function momentLabel(sky: SkyState, now: Date): string {
  if (sky.sunAltitude < -6) return t('Noite')
  if (sky.sunAltitude < 10) return t(sky.morning ? 'Aurora' : 'Pôr do sol')
  if (sky.solarNoon && Math.abs(now.getTime() - sky.solarNoon.getTime()) < 45 * MINUTE) return t('Meio-dia')
  return t(sky.morning ? 'Manhã' : 'Tarde')
}

const QUARTERS = ['Lua nova', 'Quarto crescente', 'Lua cheia', 'Quarto minguante']

function quarterNote(sky: SkyState, now: Date): string {
  const name = t(QUARTERS[sky.nextQuarter.quarter]!)
  const days = Math.round((sky.nextQuarter.date.getTime() - now.getTime()) / DAY)
  if (days <= 0) return t('{name} hoje', { name })
  if (days === 1) return t('{name} amanhã', { name })
  return t('{name} em {days} dias', { name, days })
}

/** Linha de contexto no canto inferior direito. */
export function contextNote(sky: SkyState, now: Date): string {
  const at = now.getTime()
  const rise = sky.sunrise?.getTime()
  const set = sky.sunset?.getTime()
  const sunUp = sky.sunAltitude >= -0.833

  if (rise && rise > at && rise - at < 3 * 60 * MINUTE) return t('Sol nasce em {span}', { span: formatSpan(rise - at) })
  if (!sunUp) return quarterNote(sky, now)
  if (rise && at - rise >= 0 && at - rise < 60 * MINUTE) return t('Sol nasceu há {span}', { span: formatSpan(at - rise) })
  if (set && set > at && set - at < 60 * MINUTE) return t('Hora dourada · pôr em {span}', { span: formatSpan(set - at) })
  if (set && set > at) {
    const noon = sky.solarNoon?.getTime()
    // "A pino" só com o sol alto de verdade (no inverno do sul, o meio-dia fica a uns 36°).
    const prefix = noon && Math.abs(at - noon) < 45 * MINUTE && sky.sunAltitude >= 75 ? t('Sol a pino · ') : ''
    return prefix + t('{span} até o pôr', { span: formatSpan(set - at) })
  }
  return quarterNote(sky, now)
}

export const DEFAULT_LOCATION: Location = { lat: -23.5505, lon: -46.6333, city: 'São Paulo' }

/** `?lat=-23.55&lon=-46.63&city=São Paulo`; valores inválidos caem no padrão. */
export function parseLocation(search: string): Location {
  const params = new URLSearchParams(search)
  const lat = Number.parseFloat(params.get('lat') ?? '')
  const lon = Number.parseFloat(params.get('lon') ?? '')
  const valid = Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
  if (!valid) return { ...DEFAULT_LOCATION, city: params.get('city') || DEFAULT_LOCATION.city }
  return { lat, lon, city: params.get('city') || '' }
}
