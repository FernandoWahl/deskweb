// Linha do tempo da previsão (Colinas, no modo interação): as horas de `weather.hourly` viram uma régua de 7 dias,
// e a hora escolhida vira o "tempo de agora" da cena.
import type { WeatherDay, WeatherSnapshot } from '../deskweb/types'

export interface TimelineHour {
  /** "aaaa-mm-ddThh:mm", hora local do lugar. */
  time: string
  date: Date
  temperature: number
  apparent: number | null
  code: number
  precipitationProbability: number
  precipitation: number
  windSpeed: number
  isDay: boolean
}

export interface TimelineDay {
  /** "aaaa-mm-dd" */
  key: string
  date: Date
  /** Primeira hora do dia na régua e quantas horas ele ocupa. */
  start: number
  span: number
  max: number | null
  min: number | null
}

export interface TimelineChart {
  /** Largura do viewBox: 10 unidades por hora. */
  width: number
  height: number
  /** `points` da curva de temperatura. */
  temperature: string
  /** Barras de chance de chuva, um `d` só. */
  rain: string
  /** Linhas da meia-noite. */
  midnights: string
}

/** Unidades do viewBox por hora. */
export const HOUR_WIDTH = 10

/** "aaaa-mm-ddThh:mm" como hora local; null se não for desse jeito. */
export function parseLocalTime(time: string): Date | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(time)
  if (!m) return null
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4] ?? 0), Number(m[5] ?? 0))
}

/** Horas usáveis da previsão (com hora válida, temperatura e condição), na ordem em que vieram. */
export function timelineHours(snapshot: WeatherSnapshot | null | undefined): TimelineHour[] {
  const hours: TimelineHour[] = []
  for (const h of snapshot?.hourly ?? []) {
    const date = parseLocalTime(h.time)
    if (!date || h.temperature == null || h.code == null) continue
    hours.push({
      time: h.time,
      date,
      temperature: h.temperature,
      apparent: h.apparent ?? null,
      code: h.code,
      precipitationProbability: h.precipitationProbability ?? 0,
      precipitation: h.precipitation ?? 0,
      windSpeed: h.windSpeed ?? 0,
      isDay: h.isDay ?? (date.getHours() >= 6 && date.getHours() < 18),
    })
  }
  return hours
}

/** Os dias que a régua cobre, com máxima e mínima de `daily` (ou das próprias horas, se faltar). */
export function timelineDays(hours: TimelineHour[], daily: WeatherDay[] | null | undefined): TimelineDay[] {
  const days: TimelineDay[] = []
  hours.forEach((h, i) => {
    const key = h.time.slice(0, 10)
    const last = days[days.length - 1]
    if (last && last.key === key) {
      last.span++
      return
    }
    days.push({ key, date: parseLocalTime(key) ?? h.date, start: i, span: 1, max: null, min: null })
  })
  for (const day of days) {
    const fromDaily = daily?.find((d) => d.date === day.key)
    const temps = hours.slice(day.start, day.start + day.span).map((h) => h.temperature)
    day.max = fromDaily?.max ?? Math.max(...temps)
    day.min = fromDaily?.min ?? Math.min(...temps)
  }
  return days
}

/** Desenho da régua: curva de temperatura no alto, chance de chuva em barras embaixo. */
export function timelineChart(hours: TimelineHour[], height = 80): TimelineChart {
  const width = Math.max(hours.length, 1) * HOUR_WIDTH
  if (!hours.length) return { width, height, temperature: '', rain: '', midnights: '' }
  const temps = hours.map((h) => h.temperature)
  const low = Math.min(...temps) - 1
  const high = Math.max(...temps) + 1
  // A curva fica entre 10% e 60% da altura; as barras de chuva, no máximo 40%, coladas embaixo.
  const y = (t: number) => round(height * 0.6 - ((t - low) / (high - low)) * height * 0.5)
  const temperature = hours.map((h, i) => `${i * HOUR_WIDTH + HOUR_WIDTH / 2},${y(h.temperature)}`).join(' ')
  let rain = ''
  let midnights = ''
  hours.forEach((h, i) => {
    const bar = round((Math.min(Math.max(h.precipitationProbability, 0), 100) / 100) * height * 0.4)
    if (bar > 0) rain += `M${i * HOUR_WIDTH + 1} ${height}h${HOUR_WIDTH - 2}v-${bar}h-${HOUR_WIDTH - 2}z`
    if (i > 0 && h.date.getHours() === 0) midnights += `M${i * HOUR_WIDTH} 0V${height}`
  })
  return { width, height, temperature, rain, midnights }
}

/** O tempo da cena numa hora da previsão: o resto (rajadas, chuva recente) não existe na previsão. */
export function snapshotAt(base: WeatherSnapshot, hour: TimelineHour): WeatherSnapshot {
  return {
    temperature: hour.temperature,
    apparent: hour.apparent ?? undefined,
    code: hour.code,
    windSpeed: hour.windSpeed,
    windGusts: hour.windSpeed,
    isDay: hour.isDay,
    rainRecently: false,
    updatedAt: hour.time,
    hourly: base.hourly,
    daily: base.daily,
  }
}

function round(n: number): number {
  return Math.round(n * 10) / 10
}
