// Paisagens do rodapé do céu. Todas desenhadas numa caixa de 1440×340 (esticada na largura da tela),
// em três camadas do fundo para a frente, pintadas com as cores `mountains` da paleta.
// A camada da frente sempre cobre pelo menos ~140 px de baixo, onde fica a faixa de informações.
import { seeded } from './geometry'

export const BOX = { width: 1440, height: 340 } as const

export const LANDSCAPES = ['mountains', 'hills', 'dunes', 'sea', 'city', 'forest', 'lake', 'field'] as const
export type Landscape = (typeof LANDSCAPES)[number]
export const DEFAULT_LANDSCAPE: Landscape = 'mountains'

export const LANDSCAPE_TITLES: Record<Landscape, string> = {
  mountains: 'Montanhas',
  hills: 'Colinas',
  dunes: 'Dunas',
  sea: 'Mar',
  city: 'Cidade',
  forest: 'Floresta',
  lake: 'Lago',
  field: 'Campo',
}

export function parseLandscape(value: unknown): Landscape | null {
  return typeof value === 'string' && (LANDSCAPES as readonly string[]).includes(value) ? (value as Landscape) : null
}

export type Point = readonly [number, number]
const { width: W, height: H } = BOX
const close = (d: string) => `${d} L${W} ${H} L0 ${H} Z`
const r1 = (n: number) => Math.round(n * 10) / 10

/** Curva suave passando pelos pontos (Catmull-Rom convertido em Bézier). */
export function smoothLine(points: readonly Point[]): string {
  let d = `M${points[0]![0]} ${points[0]![1]}`
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i - 1] ?? points[i]!
    const p1 = points[i]!
    const p2 = points[i + 1]!
    const p3 = points[i + 2] ?? p2
    const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6]
    const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6]
    d += ` C${r1(c1[0]!)} ${r1(c1[1]!)} ${r1(c2[0]!)} ${r1(c2[1]!)} ${p2[0]} ${p2[1]}`
  }
  return d
}

const smoothLayer = (points: readonly Point[]) => close(smoothLine(points))

// ——— Montanhas (o desenho original) ———
const MOUNTAIN_POINTS: readonly (readonly Point[])[] = [
  [[0, 120], [140, 70], [260, 110], [420, 40], [560, 100], [700, 60], [860, 120], [1010, 50], [1180, 105], [1310, 70], [1440, 100]],
  [[0, 140], [180, 90], [330, 130], [500, 75], [690, 135], [860, 95], [1040, 140], [1220, 90], [1440, 130]],
  [[0, 190], [220, 150], [460, 185], [720, 155], [980, 190], [1200, 160], [1440, 185]],
]
const polyline = (points: readonly Point[]) => points.map(([x, y], i) => `${i ? 'L' : 'M'}${x} ${y}`).join(' ')
export const MOUNTAIN_PATHS = MOUNTAIN_POINTS.map(polyline) as unknown as readonly [string, string, string]

/** Pontos do topo de cada camada (fundo, meio, frente), para pôr coisas no chão. Mar, lago, cidade e floresta não têm. */
export const LAYER_POINTS: Partial<Record<Landscape, readonly (readonly Point[])[]>> = {
  mountains: MOUNTAIN_POINTS,
  hills: [
    [[0, 110], [240, 70], [520, 105], [800, 60], [1100, 100], [1440, 75]],
    [[0, 150], [300, 105], [640, 145], [960, 110], [1260, 140], [1440, 120]],
    [[0, 185], [360, 150], [760, 180], [1120, 150], [1440, 175]],
  ],
  dunes: [
    [[0, 140], [420, 108], [900, 140], [1300, 104], [1440, 118]],
    [[0, 172], [520, 136], [1020, 168], [1440, 142]],
    [[0, 190], [640, 160], [1200, 188], [1440, 176]],
  ],
  field: [
    [[0, 150], [360, 128], [760, 150], [1120, 124], [1440, 145]],
    [[0, 176], [420, 154], [900, 180], [1440, 160]],
    [[0, 198], [500, 182], [1000, 198], [1440, 188]],
  ],
}

// ——— Mar: ondas que se repetem a cada 1440, para deslizarem sem emenda ———
export const SEA_HORIZON = 150

/** Faixa de água com o topo ondulado, com o dobro da largura (anda 1440 e recomeça). */
export function waveBand(top: number, amplitude: number, wavelength: number): string {
  const points: Point[] = []
  for (let x = 0; x <= W * 2; x += wavelength / 4) {
    points.push([x, r1(top + amplitude * Math.sin((x / wavelength) * Math.PI * 2))])
  }
  return `${smoothLine(points)} L${W * 2} ${H} L0 ${H} Z`
}

// ——— Lago: montanhas até a margem e o reflexo delas na água ———
export const LAKE_SHORE = 200

// ——— Cidade ———
export interface CityWindow {
  x: number
  y: number
  /** Acesa à noite. */
  lit: boolean
  /** Algumas acendem e apagam devagar: período em segundos, ou 0. */
  period: number
  delay: number
  /** Posição fixa de 0 a 1: com a CPU, acendem as de rank menor primeiro. */
  rank: number
}

export const WINDOW_SIZE = { width: 5, height: 7 } as const

function skyline(rand: () => number, minW: number, maxW: number, minTop: number, maxTop: number) {
  const blocks: { x: number; w: number; top: number }[] = []
  for (let x = 0; x < W; ) {
    const w = Math.round(minW + rand() * (maxW - minW))
    blocks.push({ x, w: Math.min(w, W - x), top: Math.round(minTop + rand() * (maxTop - minTop)) })
    x += w
  }
  let d = `M0 ${H}`
  for (const b of blocks) d += ` L${b.x} ${b.top} L${b.x + b.w} ${b.top}`
  return { blocks, d: `${d} L${W} ${H} Z` }
}

export function makeCity() {
  const rand = seeded(1789)
  const back = skyline(rand, 28, 70, 60, 135)
  const mid = skyline(rand, 40, 90, 100, 165)
  const front = skyline(rand, 60, 140, 172, 200)
  const lowestFront = Math.min(...front.blocks.map((b) => b.top))
  const windows: CityWindow[] = []
  for (const b of mid.blocks) {
    for (let x = b.x + 7; x + WINDOW_SIZE.width <= b.x + b.w - 5; x += 12) {
      for (let y = b.top + 9; y + WINDOW_SIZE.height < lowestFront; y += 14) {
        const lit = rand() < 0.38
        const blink = rand() < 0.07
        const rank = (Math.sin(windows.length * 12.9898) * 43758.5453) % 1
        windows.push({ x, y, lit, period: blink ? Math.round(40 + rand() * 80) : 0, delay: Math.round(rand() * 120), rank: Math.abs(rank) })
      }
    }
  }
  return { layers: [back.d, mid.d, front.d] as const, windows }
}

// ——— Floresta: pinheiros de dois andares sobre uma base ———
function pine(x: number, base: number, h: number, w: number) {
  const p = (dx: number, dy: number) => `${r1(x + dx)} ${r1(base - dy)}`
  return `M${p(-w / 2, 0)} L${p(-w * 0.2, h * 0.45)} L${p(-w * 0.38, h * 0.45)} L${p(0, h)} L${p(w * 0.38, h * 0.45)} L${p(w * 0.2, h * 0.45)} L${p(w / 2, 0)} Z`
}

function treeRow(rand: () => number, base: number, h: [number, number], w: [number, number], step: [number, number]) {
  let d = `M0 ${base} L${W} ${base} L${W} ${H} L0 ${H} Z`
  for (let x = -10; x < W + 20; x += step[0] + rand() * (step[1] - step[0])) {
    d += ` ${pine(x, base + 2, h[0] + rand() * (h[1] - h[0]), w[0] + rand() * (w[1] - w[0]))}`
  }
  return d
}

export function makeForest() {
  const rand = seeded(2024)
  return [
    treeRow(rand, 150, [25, 50], [20, 30], [12, 20]),
    treeRow(rand, 182, [40, 75], [26, 40], [18, 28]),
    treeRow(rand, 205, [55, 100], [34, 52], [26, 40]),
  ] as const
}

// ——— Campo: colinas baixas e vagalumes à noite ———
export interface Firefly {
  left: number
  bottom: number
  drift: number
  pulse: number
  delay: number
}

export function makeFireflies(count = 22): Firefly[] {
  const rand = seeded(99)
  return Array.from({ length: count }, () => ({
    left: rand() * 100,
    bottom: 20 + rand() * 150, // até o topo do campo
    drift: 9 + rand() * 9,
    pulse: 2 + rand() * 3,
    delay: rand() * 8,
  }))
}

/** Camadas de cada paisagem que são só silhuetas (o mar e o lago têm desenho próprio). */
export function silhouettes(landscape: Landscape): readonly [string, string, string] | null {
  switch (landscape) {
    case 'mountains':
      return MOUNTAIN_PATHS.map(close) as unknown as [string, string, string]
    case 'hills':
    case 'dunes':
    case 'field':
      return LAYER_POINTS[landscape]!.map(smoothLayer) as unknown as [string, string, string]
    case 'city':
      return makeCity().layers
    case 'forest':
      return makeForest()
    case 'sea':
    case 'lake':
      return null
  }
}
