// Chuvas de meteoros anuais: datas de pico, período de atividade, taxa no pico (ZHR) e radiante, pela
// tabela da International Meteor Organization (valores médios; o pico real varia ~1 dia de um ano para outro).
// Na chuva, as estrelas cadentes ficam mais frequentes e saem do radiante, como no céu de verdade.

import type { Arc } from './geometry'
import type { Location } from './astro'
import { project, toHorizon, localSiderealDegrees } from './starfield'

export interface Shower {
  id: string
  name: { pt: string; en: string; es: string }
  /** Pico: mês (1–12) e dia. */
  peak: [number, number]
  /** Dias de atividade antes e depois do pico. */
  before: number
  after: number
  /** Meteoros por hora no pico, com céu ideal. */
  zhr: number
  /** Radiante (AR e declinação, graus). */
  ra: number
  dec: number
}

export const SHOWERS: readonly Shower[] = [
  { id: 'quadrantids', name: { pt: 'Quadrântidas', en: 'Quadrantids', es: 'Cuadrántidas' }, peak: [1, 3], before: 6, after: 9, zhr: 110, ra: 230, dec: 49 },
  { id: 'lyrids', name: { pt: 'Líridas', en: 'Lyrids', es: 'Líridas' }, peak: [4, 22], before: 8, after: 8, zhr: 18, ra: 271, dec: 34 },
  { id: 'eta-aquariids', name: { pt: 'Eta Aquáridas', en: 'Eta Aquariids', es: 'Eta Acuáridas' }, peak: [5, 6], before: 17, after: 22, zhr: 50, ra: 338, dec: -1 },
  { id: 'perseids', name: { pt: 'Perseidas', en: 'Perseids', es: 'Perseidas' }, peak: [8, 12], before: 26, after: 12, zhr: 100, ra: 48, dec: 58 },
  { id: 'orionids', name: { pt: 'Oriônidas', en: 'Orionids', es: 'Oriónidas' }, peak: [10, 21], before: 19, after: 17, zhr: 20, ra: 95, dec: 16 },
  { id: 'leonids', name: { pt: 'Leônidas', en: 'Leonids', es: 'Leónidas' }, peak: [11, 17], before: 11, after: 13, zhr: 15, ra: 152, dec: 22 },
  { id: 'geminids', name: { pt: 'Geminídeas', en: 'Geminids', es: 'Gemínidas' }, peak: [12, 14], before: 10, after: 6, zhr: 150, ra: 112, dec: 33 },
]

const DAY = 86_400_000

/** Dias do pico mais próximo (negativo antes do pico), olhando o ano anterior, o atual e o seguinte. */
export function daysFromPeak(shower: Shower, date: Date): number {
  let best = Number.POSITIVE_INFINITY
  for (const dy of [-1, 0, 1]) {
    const peak = new Date(date.getFullYear() + dy, shower.peak[0] - 1, shower.peak[1], 12)
    const d = (date.getTime() - peak.getTime()) / DAY
    if (Math.abs(d) < Math.abs(best)) best = d
  }
  return best
}

export interface ShowerActivity {
  shower: Shower
  /** 0–1: 1 no pico, cai nos dias em volta e chega a 0 nas pontas do período. */
  level: number
  /** No pico (±1 dia): a faixa de baixo avisa. */
  peak: boolean
}

/** Chuva ativa agora (a mais forte, se houver mais de uma). */
export function showerAt(date: Date): ShowerActivity | null {
  let best: ShowerActivity | null = null
  for (const shower of SHOWERS) {
    const d = daysFromPeak(shower, date)
    if (d < -shower.before || d > shower.after) continue
    // Sobe e desce em ~2 dias de cada lado do pico; uma cauda fraca no resto do período.
    const level = Math.max(Math.exp(-((d / 1.6) ** 2)), 0.08)
    if (!best || level * shower.zhr > best.level * best.shower.zhr) best = { shower, level, peak: Math.abs(d) <= 1 }
  }
  return best
}

/**
 * Quantas vezes mais estrelas cadentes que numa noite comum: até 6× no pico das grandes chuvas,
 * menos com o radiante baixo (metade dos meteoros fica abaixo do horizonte).
 */
export function showerRate(activity: ShowerActivity | null, radiantAltitude: number): number {
  if (!activity || radiantAltitude <= 0) return 1
  const strength = Math.min(5, (activity.level * activity.shower.zhr) / 20)
  return 1 + strength * Math.sin((Math.min(90, radiantAltitude) * Math.PI) / 180)
}

export interface ShowerSky {
  activity: ShowerActivity
  rate: number
  /** Radiante na tela (px) — os meteoros saem dele. */
  radiant: { x: number; y: number }
  radiantAltitude: number
}

/** Chuva ativa com o radiante projetado na tela (mesma projeção das estrelas). */
export function showerSky(date: Date, location: Location, arc: Arc): ShowerSky | null {
  const activity = showerAt(date)
  if (!activity) return null
  const h = toHorizon(activity.shower.ra, activity.shower.dec, localSiderealDegrees(date, location.lon), location.lat)
  if (h.altitude <= 0) return null
  const p = project(h, location.lat, arc)
  return { activity, rate: showerRate(activity, h.altitude), radiant: { x: p.x, y: p.y }, radiantAltitude: h.altitude }
}
