// Clima no deserto: lá não chove nem fica nublado como nas outras paisagens. O tempo real vira
// um fenômeno de deserto: nuvens viram poeira no ar, chuva vira virga (chuva que evapora antes do chão),
// tempestade vira tempestade de areia, neve e geada viram geada nas cristas, calor vira miragem.
import { LAYER_POINTS } from './landscapes'
import type { Climate, WeatherScene } from './weather'

export interface DesertWeather {
  /** Poeira suspensa (calima): deixa o céu bege e o sol pálido. 0 a 1. */
  dust: number
  /** Chuva que evapora no ar, pendurada em nuvens altas. 0 a 1. */
  virga: number
  /** Tempestade de areia: céu alaranjado e a caravana parada, abaixada. */
  sandstorm: boolean
  /** Névoa baixa nas baixadas entre as dunas. 0 a 1. */
  mist: number
  /** Geada branca nas cristas. */
  frost: boolean
  /** Miragem no horizonte (lago falso). 0 a 1. */
  mirage: number
  /** Areia voando das cristas. 0 a 1. */
  sandLift: number
  /** Areia escurecida pela umidade. 0 a 1. */
  wetSand: number
  /** Flores do deserto depois da chuva. */
  bloom: boolean
  /** Redemoinhos de poeira mais frequentes. */
  devils: boolean
}

export interface DesertMoment {
  hour: number
  /** Sol acima do horizonte. */
  day: boolean
  /** Uso de CPU do Mac (0 a 100): esquenta a miragem e levanta mais areia. */
  cpu: number | null
  /** Choveu nas últimas horas (do tempo real). */
  rainRecently: boolean
}

const clamp01 = (n: number) => Math.min(1, Math.max(0, n))
const WET: readonly Climate[] = ['drizzle', 'rain', 'showers']
const SUNNY: readonly Climate[] = ['clear', 'partly', 'heat', 'wind']

/** Quanto a CPU acima de 60% esquenta o deserto (0 a 1). */
export function cpuHeat(cpu: number | null): number {
  return cpu === null ? 0 : clamp01((cpu - 60) / 40)
}

/** Do clima real (ou nenhum) para o que o deserto mostra. */
export function desertWeather(scene: WeatherScene | null, at: DesertMoment): DesertWeather {
  const climate: Climate = scene?.climate ?? 'clear'
  const wind = scene?.wind ?? 0.15
  const heat = cpuHeat(at.cpu)
  const sandstorm = climate === 'storm'
  const virga = WET.includes(climate) ? Math.max(0.35, scene?.rain ?? 0) : 0
  const mist = climate === 'fog' ? (scene?.fog ?? 0.6) : 0
  const byClimate = climate === 'cloudy' ? 0.5 : climate === 'partly' ? 0.18 : virga > 0 ? 0.15 : 0
  const dust = sandstorm ? 1 : clamp01(Math.max(byClimate, (scene?.clouds ?? 0) * 0.45))
  const noon = at.day && at.hour >= 10 && at.hour <= 16 && SUNNY.includes(climate)
  const mirage = !at.day || sandstorm || virga > 0 || mist > 0 ? 0 : clamp01(Math.max(scene?.heat ? 1 : 0, noon ? 0.5 : 0) + heat * 0.4)
  return {
    dust,
    virga,
    sandstorm,
    mist,
    frost: climate === 'snow' || climate === 'frost',
    mirage,
    sandLift: sandstorm ? 1 : clamp01(wind * 1.2 + (scene?.strongWind ? 0.3 : 0) + heat * 0.3),
    wetSand: virga > 0 ? 0.4 : climate === 'snow' ? 0.3 : 0,
    bloom: at.rainRecently || climate === 'rainbow',
    devils: climate === 'partly' || climate === 'wind' || climate === 'heat',
  }
}

/** O clima que o resto da cena desenha no deserto: sem nuvens, chuva, neve, neblina nem arco-íris. */
export function desertSky(scene: WeatherScene): WeatherScene {
  return {
    ...scene,
    clouds: 0,
    overcast: 0,
    rain: 0,
    drizzle: false,
    snow: 0,
    hail: false,
    fog: 0,
    // Na tempestade de areia, relâmpago seco ao longe.
    lightning: scene.climate === 'storm' && scene.lightning,
    // O vento forte do deserto é desenhado como areia, não como folhas.
    strongWind: false,
    rainbow: false,
  }
}

/** Quanto o céu fica encoberto no deserto (vela o sol, a lua e as estrelas). */
export function desertCover(d: DesertWeather): number {
  return d.sandstorm ? 0.85 : d.dust * 0.6
}

/** Cristas (pontos mais altos) de uma camada das dunas, em unidades da caixa. */
export function duneCrests(layer: 0 | 1 | 2): { x: number; y: number; index: number }[] {
  const points = LAYER_POINTS.dunes?.[layer] ?? []
  return points.flatMap(([x, y], index) => {
    const prev = points[index - 1]
    const next = points[index + 1]
    return prev && next && prev[1] > y && next[1] > y ? [{ x, y, index }] : []
  })
}

export interface DuneFace {
  /** Crista (x) e baixada vizinha do lado da sombra. */
  crest: number
  trough: number
}

/**
 * Faces de sombra das dunas de uma camada: de cada crista até a baixada do lado oposto ao sol.
 * `sunX` de 0 a 1440 (unidades da caixa).
 */
export function duneShadeFaces(layer: 0 | 1 | 2, sunX: number): DuneFace[] {
  const points = LAYER_POINTS.dunes?.[layer] ?? []
  return duneCrests(layer).map((c) => {
    const side = sunX <= c.x ? points[c.index + 1]! : points[c.index - 1]!
    return { crest: c.x, trough: side[0] }
  })
}
