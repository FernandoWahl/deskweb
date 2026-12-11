// Vida nos biomas: estação, hora do dia, Réveillon e o chão de cada paisagem (para quem anda por ele).
import { BOX, LAYER_POINTS, type Landscape, type Point } from './landscapes'
import { seeded } from './geometry'

export const SEASONS = ['spring', 'summer', 'autumn', 'winter'] as const
export type Season = (typeof SEASONS)[number]

export function parseSeason(value: unknown): Season | null {
  return typeof value === 'string' && (SEASONS as readonly string[]).includes(value) ? (value as Season) : null
}

/** Estação astronômica aproximada pelo mês; no hemisfério sul, invertida. */
export function seasonFor(date: Date, latitude: number): Season {
  const m = date.getMonth()
  const north: Season = m >= 2 && m <= 4 ? 'spring' : m >= 5 && m <= 7 ? 'summer' : m >= 8 && m <= 10 ? 'autumn' : 'winter'
  if (latitude >= 0) return north
  const flip: Record<Season, Season> = { spring: 'autumn', summer: 'winter', autumn: 'spring', winter: 'summer' }
  return flip[north]
}

/** Fogos: de 31/12 às 23h50 até 1/1 às 0h40, na hora local. */
export function isNewYear(date: Date): boolean {
  const [m, d, h, min] = [date.getMonth(), date.getDate(), date.getHours(), date.getMinutes()]
  return (m === 11 && d === 31 && h === 23 && min >= 50) || (m === 0 && d === 1 && h === 0 && min < 40)
}

export interface Moments {
  /** Sol acima do horizonte. */
  day: boolean
  /** Do fim da madrugada até o sol subir um pouco. */
  dawn: boolean
  /** Do sol baixo à tarde até o começo da noite. */
  dusk: boolean
}

export function momentsFor(sunAltitude: number, morning: boolean): Moments {
  return {
    day: sunAltitude > 3,
    dawn: morning && sunAltitude > -8 && sunAltitude < 12,
    dusk: !morning && sunAltitude > -6 && sunAltitude < 10,
  }
}

// ——— O chão de cada camada ———

function bezier(a: number, b: number, c: number, d: number, t: number) {
  const u = 1 - t
  return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
}

/** Altura (y) da curva em `x`: suave (Catmull-Rom, igual ao `smoothLine`) ou em linha reta entre os pontos. */
export function curveY(points: readonly Point[], x: number, smooth = true): number {
  const first = points[0]!
  const last = points[points.length - 1]!
  if (x <= first[0]) return first[1]
  if (x >= last[0]) return last[1]
  const i = points.findIndex((p, k) => k < points.length - 1 && x >= p[0] && x <= points[k + 1]![0])
  const p1 = points[i]!
  const p2 = points[i + 1]!
  if (!smooth) return p1[1] + ((x - p1[0]) / (p2[0] - p1[0])) * (p2[1] - p1[1])
  const p0 = points[i - 1] ?? p1
  const p3 = points[i + 2] ?? p2
  const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6] as const
  const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6] as const
  let lo = 0
  let hi = 1
  for (let k = 0; k < 24; k++) {
    const t = (lo + hi) / 2
    if (bezier(p1[0], c1[0], c2[0], p2[0], t) < x) lo = t
    else hi = t
  }
  const t = (lo + hi) / 2
  return bezier(p1[1], c1[1], c2[1], p2[1], t)
}

/** Altura do chão da camada (0 fundo, 1 meio, 2 frente) da paisagem em `x`; null sem curva conhecida. */
export function groundY(landscape: Landscape, layer: 0 | 1 | 2, x: number): number | null {
  const points = LAYER_POINTS[landscape]?.[layer]
  if (!points) return null
  return curveY(points, x, landscape !== 'mountains')
}

/** Quadros de quem anda pelo chão de `from` a `to` (unidades da caixa 1440×340). */
export function walkFrames(landscape: Landscape, layer: 0 | 1 | 2, from: number, to: number, steps = 24) {
  return Array.from({ length: steps + 1 }, (_, k) => {
    const x = from + ((to - from) * k) / steps
    return { x, y: groundY(landscape, layer, Math.min(BOX.width, Math.max(0, x))) ?? 0 }
  })
}

// ——— Campo ———

export interface Tuft {
  x: number
  y: number
  /** Folhas: inclinação e altura. */
  blades: { lean: number; h: number }[]
  shade: number
  sway: number
  delay: number
}

/** Tufos de capim ao longo do topo da camada da frente do campo. */
export function makeTufts(): Tuft[] {
  const rand = seeded(733)
  const tufts: Tuft[] = []
  for (let x = 6; x < BOX.width; x += 16 + rand() * 22) {
    const count = 3 + Math.floor(rand() * 3)
    tufts.push({
      x,
      y: (groundY('field', 2, x) ?? 190) + 2 + rand() * 6,
      blades: Array.from({ length: count }, (_, k) => ({ lean: (k - (count - 1) / 2) * (3 + rand() * 3), h: 9 + rand() * 12 })),
      shade: rand(),
      sway: 3 + rand() * 2.5,
      delay: rand() * 4,
    })
  }
  return tufts
}

const FLOWER_COLORS: Record<Season, string[]> = {
  spring: ['#f6a6c8', '#ffe07a', '#ffffff', '#c9a8ff'],
  summer: ['#ffd23f', '#ff9f43', '#ffe07a'],
  autumn: ['#e07a3f', '#b0663a', '#c9a8ff'],
  winter: ['#ffffff'],
}
const FLOWER_SHARE: Record<Season, number> = { spring: 1, summer: 0.75, autumn: 0.4, winter: 0.12 }

export interface Flower {
  x: number
  y: number
  r: number
  color: string
}

/** Flores no campo: muitas e coloridas na primavera, poucas e brancas no inverno. */
export function makeFlowers(season: Season, count = 60): Flower[] {
  const rand = seeded(415)
  const colors = FLOWER_COLORS[season]
  const flowers: Flower[] = []
  for (let k = 0; k < count; k++) {
    const x = rand() * BOX.width
    const layer = rand() < 0.35 ? 1 : 2
    const depth = rand()
    const color = colors[Math.floor(rand() * colors.length)]!
    if (k / count > FLOWER_SHARE[season]) continue
    const top = groundY('field', layer, x) ?? 190
    flowers.push({ x, y: top + 4 + depth * (layer === 2 ? 40 : 10), r: layer === 2 ? 1.6 + rand() : 1 + rand() * 0.6, color })
  }
  return flowers
}

/** Vagalumes por estação: mais no verão. */
export const FIREFLIES_BY_SEASON: Record<Season, number> = { summer: 32, spring: 18, autumn: 14, winter: 5 }

// ——— Cidade ———

/** Janela acesa pela CPU: quanto mais uso, mais janelas (de 15% a 75%). `rank` de 0 a 1 é fixo por janela. */
export function litByCpu(rank: number, cpuUsage: number): boolean {
  const share = 0.15 + 0.6 * Math.min(1, Math.max(0, cpuUsage / 100))
  return rank < share
}

// ——— Fogos ———

export interface Burst {
  id: number
  x: number
  y: number
  color: string
  radius: number
  sparks: number[]
}

const FIREWORK_COLORS = ['#ffd36e', '#ff6b6b', '#7ee0ff', '#b48bff', '#8dff9a', '#ffffff']

export function makeBurst(id: number, width: number, height: number, rand = Math.random): Burst {
  const count = 18 + Math.floor(rand() * 10)
  return {
    id,
    x: width * (0.15 + rand() * 0.7),
    y: height * (0.12 + rand() * 0.3),
    color: FIREWORK_COLORS[Math.floor(rand() * FIREWORK_COLORS.length)]!,
    radius: 60 + rand() * 70,
    sparks: Array.from({ length: count }, (_, k) => (360 / count) * k + rand() * 6),
  }
}
