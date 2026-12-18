import { mixHex } from './scene'
// Quanto a lua aparece: de noite no brilho todo; de dia, se estiver acima do horizonte, fica pálida
// (sem halo nem reflexo), e some perto da lua nova (colada no sol e fina demais para se ver).
// Na lua nova, nem à noite: sem halo nem disco escuro surgindo no meio do céu.

export interface MoonVisibility {
  /** 0–1: noite (halo, reflexo na água, lado escuro do disco). */
  night: number
  /** 0–1: opacidade do disco. */
  disc: number
}

const clamp01 = (v: number) => Math.min(1, Math.max(0, v))

/** Opacidade máxima da lua de dia. */
export const DAY_MOON = 0.55

/** Abaixo deste brilho a lua (quase) nova vai sumindo também à noite: com 0% não há nada para ver. */
const NEW_MOON = 0.06

export function moonVisibility(sunAltitude: number, illumination: number): MoonVisibility {
  const night = clamp01(-sunAltitude / 6) * clamp01(illumination / NEW_MOON)
  const day = DAY_MOON * clamp01((illumination - 0.08) / 0.25)
  return { night, disc: Math.max(night, day) }
}

// ——— Luar ———
// Lua alta e cheia à noite clareia a paisagem num tom prateado e abre um caminho de luz na água. Lua baixa,
// fina ou atrás das nuvens quase não muda nada.

/** Tom do luar por camada (fundo, meio, frente). */
export const MOONLIT: readonly [string, string, string] = ['#6a7ca3', '#4f6189', '#3a4a70']
/** Quanto cada camada vai para o tom do luar com a lua cheia no alto (a da frente, mais perto, menos). */
const MOONLIT_WEIGHT = [0.42, 0.36, 0.28] as const

/**
 * Luar de 0 a 1. `moonOpacity` já traz a noite, as nuvens e a lua acima do horizonte; a fase pesa mais que
 * linear (meia lua clareia bem menos que a cheia) e a lua baixa (menos de 20°) clareia menos.
 */
export function moonlightLevel(moonOpacity: number, illumination: number, altitude: number): number {
  return clamp01(moonOpacity) * clamp01(illumination) ** 1.5 * clamp01(altitude / 20)
}

/** As cores da paisagem com o luar por cima. */
export function moonlit(colors: readonly [string, string, string], level: number): [string, string, string] {
  if (level <= 0) return [...colors] as [string, string, string]
  return colors.map((c, i) => mixHex(c, MOONLIT[i]!, level * MOONLIT_WEIGHT[i]!)) as [string, string, string]
}
