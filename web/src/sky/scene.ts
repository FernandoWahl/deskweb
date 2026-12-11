// Cores das quatro cenas do design (canvas "Paisagem do céu") e a mistura entre elas pela altura do sol.

type RGBA = [number, number, number, number]

export interface Palette {
  id: 'aurora' | 'dia' | 'por-do-sol' | 'noite'
  sky: string
  sun: string
  halo: RGBA
  glow: RGBA
  mountains: [string, string, string]
  stars: number
}

export const PALETTES: Record<Palette['id'], Palette> = {
  aurora: {
    id: 'aurora',
    sky: 'linear-gradient(180deg, #1c2550 0%, #4a4a80 38%, #c9837f 68%, #f2c49b 100%)',
    sun: '#ffe2b8',
    halo: [255, 190, 140, 0.55],
    glow: [255, 196, 150, 0.45],
    mountains: ['#5a4f78', '#3b3660', '#24223f'],
    stars: 0.35,
  },
  dia: {
    id: 'dia',
    sky: 'linear-gradient(180deg, #1f6fc9 0%, #4f9be3 45%, #a9d3f3 100%)',
    sun: '#fffbea',
    halo: [255, 250, 220, 0.7],
    glow: [255, 255, 235, 0.45],
    mountains: ['#4f8198', '#356679', '#1f4a5a'],
    stars: 0,
  },
  'por-do-sol': {
    id: 'por-do-sol',
    sky: 'linear-gradient(180deg, #241f4d 0%, #6a3767 34%, #d4605a 66%, #f6a85c 86%, #fbd38a 100%)',
    sun: '#ffd08a',
    halo: [255, 150, 80, 0.6],
    glow: [255, 150, 90, 0.5],
    mountains: ['#7a3c5a', '#4f2747', '#2b1730'],
    stars: 0.15,
  },
  noite: {
    id: 'noite',
    sky: 'linear-gradient(180deg, #03050d 0%, #0a1130 55%, #1a2350 100%)',
    sun: '#ffffff',
    halo: [0, 0, 0, 0],
    glow: [0, 0, 0, 0],
    mountains: ['#141a33', '#0d1226', '#070a17'],
    stars: 1,
  },
}

/** Faixas da altura do sol (graus): noite até -10, crepúsculo em +4, dia a partir de +30. */
const NIGHT = -10
const TWILIGHT = 4
const DAY = 30

export interface Blend {
  /** Cena de baixo (opacidade 1). */
  base: Palette
  /** Cena de cima, com opacidade `weight`. */
  top: Palette
  weight: number
}

export function blendFor(sunAltitude: number, morning: boolean): Blend {
  const twilight = morning ? PALETTES.aurora : PALETTES['por-do-sol']
  if (sunAltitude <= NIGHT) return { base: PALETTES.noite, top: PALETTES.noite, weight: 0 }
  if (sunAltitude < TWILIGHT) {
    return { base: PALETTES.noite, top: twilight, weight: (sunAltitude - NIGHT) / (TWILIGHT - NIGHT) }
  }
  if (sunAltitude < DAY) {
    return { base: twilight, top: PALETTES.dia, weight: (sunAltitude - TWILIGHT) / (DAY - TWILIGHT) }
  }
  return { base: PALETTES.dia, top: PALETTES.dia, weight: 0 }
}

function hexToRgb(hex: string): [number, number, number] {
  const n = Number.parseInt(hex.slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

const lerp = (a: number, b: number, t: number) => a + (b - a) * t

export function mixHex(a: string, b: string, t: number): string {
  const [ar, ag, ab] = hexToRgb(a)
  const [br, bg, bb] = hexToRgb(b)
  const parts = [lerp(ar, br, t), lerp(ag, bg, t), lerp(ab, bb, t)]
  return `#${parts.map((v) => Math.round(v).toString(16).padStart(2, '0')).join('')}`
}

export function mixRgba(a: RGBA, b: RGBA, t: number): string {
  const [r, g, bl, al] = a.map((v, i) => lerp(v, b[i]!, t)) as RGBA
  return `rgba(${Math.round(r)}, ${Math.round(g)}, ${Math.round(bl)}, ${al.toFixed(3)})`
}

/** Cores já misturadas para o momento. */
export function resolveColors(blend: Blend) {
  const { base, top, weight } = blend
  return {
    sun: mixHex(base.sun, top.sun, weight),
    halo: mixRgba(base.halo, top.halo, weight),
    glow: mixRgba(base.glow, top.glow, weight),
    mountains: base.mountains.map((c, i) => mixHex(c, top.mountains[i]!, weight)) as [string, string, string],
    stars: lerp(base.stars, top.stars, weight),
  }
}
