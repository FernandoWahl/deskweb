import { currentFormat } from '../i18n/format'

const UNITS = ['B', 'KB', 'MB', 'GB', 'TB']

/** 1536 → "1,5 KB" (base 1024, no locale da página: "1.5 KB" em inglês). */
export function formatBytes(bytes: number | null | undefined, digits = 1): string {
  if (bytes == null || !Number.isFinite(bytes) || bytes < 0) return '—'
  let value = bytes
  let unit = 0
  while (value >= 1024 && unit < UNITS.length - 1) {
    value /= 1024
    unit += 1
  }
  const fraction = unit === 0 ? 0 : digits
  const options = { minimumFractionDigits: fraction, maximumFractionDigits: fraction }
  let text: string
  try {
    text = value.toLocaleString(currentFormat.value.locale, options)
  } catch {
    text = value.toLocaleString('pt-BR', options) // locale inválido vindo da URL
  }
  return `${text} ${UNITS[unit]}`
}

/** bytes/s → "1,5 MB/s". */
export function formatRate(bytesPerSecond: number | null | undefined): string {
  const text = formatBytes(bytesPerSecond)
  return text === '—' ? text : `${text}/s`
}

/** 47.3 → "47%". */
export function formatPercent(value: number | null | undefined): string {
  if (value == null || !Number.isFinite(value)) return '—'
  return `${Math.round(value)}%`
}

/** Segundos → "2d 3h", "3h 05min", "12min", "40s". */
export function formatDuration(seconds: number | null | undefined): string {
  if (seconds == null || !Number.isFinite(seconds) || seconds < 0) return '—'
  const s = Math.floor(seconds)
  const days = Math.floor(s / 86_400)
  const hours = Math.floor((s % 86_400) / 3600)
  const minutes = Math.floor((s % 3600) / 60)
  if (days > 0) return `${days}d ${hours}h`
  if (hours > 0) return `${hours}h ${String(minutes).padStart(2, '0')}min`
  if (minutes > 0) return `${minutes}min`
  return `${s}s`
}
