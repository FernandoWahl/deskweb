// Neblina rasa de manhã cedo: deita nos vales entre as camadas da paisagem e some com o sol subindo.
import type { Season } from './life'
import type { WeatherScene } from './weather'

export interface MistMoment {
  /** Altura do sol em graus. */
  sunAltitude: number
  /** Antes do meio-dia (o mesmo sol baixo à tarde não tem neblina). */
  morning: boolean
  date: Date
  season: Season
  /** Choveu há pouco: o chão úmido quase garante neblina. */
  rainRecently: boolean
}

/** Chance de amanhecer com neblina, por estação (mais no outono e no inverno). */
const CHANCE: Record<Season, number> = { autumn: 0.75, winter: 0.7, spring: 0.5, summer: 0.3 }

/** Sorteio fixo por dia: a mesma manhã tem (ou não) neblina o tempo todo. */
export function mistyDay(date: Date, season: Season): boolean {
  const day = Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86_400_000)
  const roll = (((day * 9301 + 49297) % 233280) + 233280) % 233280 / 233280
  return roll < CHANCE[season]
}

/**
 * Quanto de neblina no vale (0 a 1). Só de manhã, do fim da madrugada até o sol passar de ~14°; mais
 * fraca com vento; nunca com chuva, neve ou o céu fechado de tempestade. Neblina do tempo (`fog`) já é
 * desenhada pelo clima; aqui ela só reforça.
 */
export function valleyMist(scene: WeatherScene | null, at: MistMoment, force = false): number {
  if (!at.morning || at.sunAltitude < -6 || at.sunAltitude > 14) return 0
  if (scene && (scene.rain > 0 || scene.snow > 0 || scene.lightning || scene.strongWind)) return 0
  if (!force && !(at.rainRecently || (scene?.fog ?? 0) > 0 || mistyDay(at.date, at.season))) return 0
  // Cheia até o sol nascer (+2°), some até 14°.
  const sun = at.sunAltitude <= 2 ? 1 : 1 - (at.sunAltitude - 2) / 12
  const calm = 1 - Math.min(1, (scene?.wind ?? 0.15) / 0.45)
  return Math.round(Math.max(0, sun * calm) * 100) / 100
}
