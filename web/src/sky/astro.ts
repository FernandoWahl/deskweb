import {
  Body,
  Equator,
  Horizon,
  Illumination,
  MoonPhase,
  Observer,
  SearchHourAngle,
  SearchMoonQuarter,
  SearchRiseSet,
} from 'astronomy-engine'
import type { HorizonPosition } from './skypath'

export interface Location {
  lat: number
  lon: number
  city: string
}

export interface SkyState {
  /** Altura do sol em graus (negativa abaixo do horizonte). */
  sunAltitude: number
  /** Antes do meio-dia solar. */
  morning: boolean
  /** Posição no arco (0 = nascente, 1 = poente); null se o astro está abaixo do horizonte. */
  sunArc: number | null
  /** Posição real da lua e do sol no céu (altura, azimute e declinação). */
  moon: HorizonPosition
  sun: HorizonPosition
  sunrise: Date | null
  sunset: Date | null
  solarNoon: Date | null
  /** 0 = nova, 90 = quarto crescente, 180 = cheia, 270 = quarto minguante. */
  moonPhaseAngle: number
  /** Fração iluminada, 0–1. */
  moonIllumination: number
  nextQuarter: { quarter: 0 | 1 | 2 | 3; date: Date }
}

/** Altura do horizonte usada no nascer e no pôr (refração + raio do disco). */
const HORIZON = -0.833

function position(body: Body, date: Date, observer: Observer): HorizonPosition {
  const eq = Equator(body, date, observer, true, true)
  const hor = Horizon(date, observer, eq.ra, eq.dec, 'normal')
  return { altitude: hor.altitude, azimuth: hor.azimuth, declination: eq.dec }
}

/**
 * Fração do caminho entre o nascer e o pôr; null se o astro não está no céu.
 * Perto do horizonte, a altura e os eventos de nascer/pôr podem discordar por alguns minutos
 * (refração e raio do disco): nesse caso o astro fica na ponta do arco mais próxima.
 */
function arcPosition(body: Body, date: Date, observer: Observer, alt: number): number | null {
  if (alt < HORIZON) return null
  const lastRise = SearchRiseSet(body, observer, +1, date, -1.5)?.date
  const lastSet = SearchRiseSet(body, observer, -1, date, -1.5)?.date
  const nextSet = SearchRiseSet(body, observer, -1, date, 1.5)?.date
  const nextRise = SearchRiseSet(body, observer, +1, date, 1.5)?.date
  if (!lastRise || !nextSet) return 0.5 // sol da meia-noite ou lua circumpolar

  const t = date.getTime()
  const risenSinceLastSet = !lastSet || lastRise > lastSet
  const setsBeforeNextRise = !nextRise || nextSet < nextRise
  if (!risenSinceLastSet || !setsBeforeNextRise) {
    const sinceSet = lastSet ? t - lastSet.getTime() : Number.POSITIVE_INFINITY
    const untilRise = nextRise ? nextRise.getTime() - t : Number.POSITIVE_INFINITY
    return untilRise < sinceSet ? 0 : 1
  }

  const start = lastRise.getTime()
  const span = nextSet.getTime() - start
  if (span <= 0) return 0.5
  return Math.min(1, Math.max(0, (t - start) / span))
}

function startOfLocalDay(date: Date): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate())
}

export function computeSky(date: Date, location: Location): SkyState {
  const observer = new Observer(location.lat, location.lon, 0)
  const sun = position(Body.Sun, date, observer)
  const moon = position(Body.Moon, date, observer)
  const sunAltitude = sun.altitude

  const dayStart = startOfLocalDay(date)
  const sunrise = SearchRiseSet(Body.Sun, observer, +1, dayStart, 1)?.date ?? null
  const sunset = SearchRiseSet(Body.Sun, observer, -1, dayStart, 1)?.date ?? null
  const solarNoon = SearchHourAngle(Body.Sun, observer, 0, dayStart).time.date

  const quarter = SearchMoonQuarter(date)

  return {
    sunAltitude,
    morning: date < solarNoon,
    sunArc: arcPosition(Body.Sun, date, observer, sunAltitude),
    moon,
    sun,
    sunrise,
    sunset,
    solarNoon,
    moonPhaseAngle: MoonPhase(date),
    moonIllumination: Illumination(Body.Moon, date).phase_fraction,
    nextQuarter: { quarter: quarter.quarter as 0 | 1 | 2 | 3, date: quarter.time.date },
  }
}

const PHASES = [
  'Nova',
  'Crescente',
  'Quarto crescente',
  'Gibosa crescente',
  'Cheia',
  'Gibosa minguante',
  'Quarto minguante',
  'Minguante',
]

/** Nome da fase (chave em português, traduzida por `t`) a partir do ângulo (0–360). */
export function phaseName(angle: number): string {
  const normalized = ((angle % 360) + 360) % 360
  return PHASES[Math.floor((normalized + 22.5) / 45) % 8]!
}
