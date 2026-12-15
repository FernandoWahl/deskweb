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

function position(body: Body, date: Date, observer: Observer): HorizonPosition {
  const eq = Equator(body, date, observer, true, true)
  const hor = Horizon(date, observer, eq.ra, eq.dec, 'normal')
  return { altitude: hor.altitude, azimuth: hor.azimuth, declination: eq.dec }
}

function startOfLocalDay(date: Date): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate())
}

/** Posição do sol num instante qualquer (caminho do dia e analema). */
export function sunPositionAt(date: Date, location: Location): HorizonPosition {
  return position(Body.Sun, date, new Observer(location.lat, location.lon, 0))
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

/** Sol de 10 em 10 minutos ao longo do dia local de `date` (para o caminho pontilhado). */
export function sunDayPath(date: Date, location: Location): HorizonPosition[] {
  const start = startOfLocalDay(date).getTime()
  const out: HorizonPosition[] = []
  for (let m = 0; m <= 24 * 60; m += 10) out.push(sunPositionAt(new Date(start + m * 60_000), location))
  return out
}

/** Sol na mesma hora do relógio de `date`, uma vez por semana no ano todo: desenha o 8 (analema). */
export function analemmaPositions(date: Date, location: Location): HorizonPosition[] {
  const out: HorizonPosition[] = []
  for (let week = 0; week < 53; week++) {
    const d = new Date(date.getFullYear(), 0, 1 + week * 7, date.getHours(), date.getMinutes())
    out.push(sunPositionAt(d, location))
  }
  return out
}
