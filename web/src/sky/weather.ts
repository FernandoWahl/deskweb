// Clima da cena: do tempo da Open-Meteo (código WMO, vento, temperatura) para o que desenhar.
// Os 13 climas são os do canvas "Clima". Na URL, `?weather=rain` força um clima para testar.
import type { WeatherSnapshot } from '../deskweb/types'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'

export const CLIMATES = [
  'clear',
  'partly',
  'cloudy',
  'fog',
  'drizzle',
  'rain',
  'showers',
  'storm',
  'snow',
  'wind',
  'heat',
  'frost',
  'rainbow',
] as const
export type Climate = (typeof CLIMATES)[number]

export const CLIMATE_TITLES: Record<Climate, string> = {
  clear: 'Céu limpo',
  partly: 'Poucas nuvens',
  cloudy: 'Nublado',
  fog: 'Neblina',
  drizzle: 'Garoa',
  rain: 'Chuva',
  showers: 'Pancadas de chuva',
  storm: 'Tempestade',
  snow: 'Neve',
  wind: 'Vento forte',
  heat: 'Calor',
  frost: 'Geada',
  rainbow: 'Arco-íris',
}

/** Rajadas acima disso (km/h) contam como vento forte. */
export const STRONG_GUSTS = 40
/** Acima disso (°C), calor: o ar tremula no horizonte. */
export const HOT = 32
/** Abaixo disso (°C), entre 4h e 9h, geada nas paisagens. */
export const FROSTY = 3
/** O arco-íris só aparece com o sol abaixo de 42° (e acima do horizonte). */
export const RAINBOW_MAX_SUN = 42

/** O que a cena desenha. Intensidades de 0 a 1. */
export interface WeatherScene {
  climate: Climate
  /** "Chuva fraca", "Nublado"... */
  label: string
  temperature: number
  /** Cobertura de nuvens: esconde estrelas e enfraquece o sol e a lua. */
  clouds: number
  /** Céu acinzentado (nuvens carregadas). */
  overcast: number
  rain: number
  drizzle: boolean
  snow: number
  hail: boolean
  fog: number
  lightning: boolean
  /** Força do vento: inclina a chuva, apressa as nuvens, balança o capim e gira o moinho. */
  wind: number
  strongWind: boolean
  heat: boolean
  frost: boolean
  rainbow: boolean
}

export function conditionLabel(code: number): string {
  if (code === 0) return 'Céu limpo'
  if (code === 1) return 'Poucas nuvens'
  if (code === 2) return 'Parcialmente nublado'
  if (code === 3) return 'Nublado'
  if (code === 45 || code === 48) return 'Neblina'
  if (code === 51 || code === 53 || code === 55) return 'Garoa'
  if (code === 56 || code === 57) return 'Garoa congelante'
  if (code === 61) return 'Chuva fraca'
  if (code === 63) return 'Chuva'
  if (code === 65) return 'Chuva forte'
  if (code === 66 || code === 67) return 'Chuva congelante'
  if (code >= 71 && code <= 77) return 'Neve'
  if (code === 80 || code === 81) return 'Pancadas de chuva'
  if (code === 82) return 'Pancadas fortes'
  if (code === 85 || code === 86) return 'Pancadas de neve'
  if (code === 95) return 'Tempestade'
  if (code === 96 || code === 99) return 'Tempestade com granizo'
  return 'Tempo indefinido'
}

type Base = Pick<WeatherScene, 'clouds' | 'overcast' | 'rain' | 'drizzle' | 'snow' | 'hail' | 'fog' | 'lightning'> & {
  climate: Climate
}

const calm = { rain: 0, drizzle: false, snow: 0, hail: false, fog: 0, lightning: false }

/** O que cada código WMO desenha, antes de vento, calor, geada e arco-íris. */
function baseFor(code: number): Base {
  if (code === 0) return { climate: 'clear', clouds: 0, overcast: 0, ...calm }
  if (code === 1) return { climate: 'partly', clouds: 0.25, overcast: 0, ...calm }
  if (code === 2) return { climate: 'partly', clouds: 0.45, overcast: 0.05, ...calm }
  if (code === 3) return { climate: 'cloudy', clouds: 0.9, overcast: 0.4, ...calm }
  if (code === 45 || code === 48) return { climate: 'fog', clouds: 0.6, overcast: 0.3, ...calm, fog: 0.85 }
  if (code >= 51 && code <= 57) {
    return { climate: 'drizzle', clouds: 0.9, overcast: 0.45, ...calm, rain: code >= 55 ? 0.4 : 0.28, drizzle: true }
  }
  if (code >= 61 && code <= 67) {
    const rain = code === 61 || code === 66 ? 0.45 : code === 63 ? 0.65 : 0.9
    return { climate: 'rain', clouds: 1, overcast: 0.55, ...calm, rain }
  }
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) {
    const snow = code === 71 || code === 85 ? 0.45 : code === 73 ? 0.7 : 0.9
    return { climate: 'snow', clouds: 0.95, overcast: 0.4, ...calm, snow }
  }
  if (code >= 80 && code <= 82) {
    return { climate: 'showers', clouds: 0.8, overcast: 0.5, ...calm, rain: code === 80 ? 0.6 : code === 81 ? 0.8 : 1 }
  }
  if (code >= 95 && code <= 99) {
    return { climate: 'storm', clouds: 1, overcast: 0.8, ...calm, rain: 0.9, hail: code !== 95, lightning: true }
  }
  return { climate: 'clear', clouds: 0, overcast: 0, ...calm }
}

const clamp01 = (n: number) => Math.min(1, Math.max(0, n))

export interface WeatherMoment {
  sunAltitude: number
  /** Hora local, 0 a 23. */
  hour: number
}

/**
 * Do tempo para a cena. Prioridade do clima principal: o que cai do céu e a neblina; depois arco-íris,
 * geada, calor e vento forte; senão, a cobertura de nuvens. `force` ignora hora e sol (para `?weather=`).
 */
export function classifyWeather(w: WeatherSnapshot, at: WeatherMoment, force = false): WeatherScene {
  const base = baseFor(w.code)
  const dry = base.rain === 0 && base.snow === 0 && base.fog === 0
  const strongWind = w.windGusts > STRONG_GUSTS
  const rainbow =
    dry && w.code <= 3 && w.rainRecently && (force || (at.sunAltitude > 0 && at.sunAltitude < RAINBOW_MAX_SUN))
  const frost = dry && w.temperature < FROSTY && (force || (at.hour >= 4 && at.hour <= 9))
  const heat = dry && w.temperature > HOT

  let climate = base.climate
  let label = conditionLabel(w.code)
  if (dry) {
    if (rainbow) climate = 'rainbow'
    else if (frost) climate = 'frost'
    else if (heat) climate = 'heat'
    else if (strongWind) climate = 'wind'
    if (climate !== base.climate) label = CLIMATE_TITLES[climate]
  }

  return {
    ...base,
    climate,
    label,
    temperature: w.temperature,
    // Depois da chuva o céu abre um pouco; com calor, quase sem nuvens.
    clouds: rainbow ? Math.min(base.clouds, 0.35) : base.clouds,
    wind: clamp01((w.windGusts - 8) / 60),
    strongWind,
    heat,
    frost,
    rainbow,
  }
}

export function parseClimate(value: unknown): Climate | null {
  return typeof value === 'string' && (CLIMATES as readonly string[]).includes(value) ? (value as Climate) : null
}

/** Tempo de exemplo de cada clima, para `?weather=`. */
export function presetWeather(climate: Climate): WeatherSnapshot {
  const at = (code: number, temperature: number, windGusts = 18, rainRecently = false): WeatherSnapshot => ({
    temperature,
    code,
    windSpeed: windGusts * 0.6,
    windGusts,
    isDay: true,
    rainRecently,
    updatedAt: '',
  })
  switch (climate) {
    case 'clear': return at(0, 24)
    case 'partly': return at(1, 24)
    case 'cloudy': return at(3, 21)
    case 'fog': return at(45, 16, 6)
    case 'drizzle': return at(53, 18)
    case 'rain': return at(63, 19, 25)
    case 'showers': return at(81, 22, 30)
    case 'storm': return at(95, 23, 55)
    case 'snow': return at(73, -2, 15)
    case 'wind': return at(2, 18, 65)
    case 'heat': return at(0, 36, 10)
    case 'frost': return at(0, 1, 5)
    case 'rainbow': return at(2, 20, 15, true)
  }
}

/** "23° · Nublado" */
export function weatherSummary(scene: WeatherScene): string {
  return `${fmt().temperature(scene.temperature)} · ${t(scene.label)}`
}
