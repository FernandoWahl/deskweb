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
