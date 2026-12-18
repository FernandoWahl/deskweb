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

export { isNewYear } from './holidays'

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
  // Montanhas e as cristas do glaciar (fundo e meio) são linhas retas; o resto, curvas suaves.
  return curveY(points, x, landscape !== 'mountains' && !(landscape === 'glacier' && layer < 2))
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

export type CityAgentState = 'idle' | 'waiting' | 'working'

/** Janela acesa pela CPU: quanto mais uso, mais janelas (de 15% a 75%). `rank` de 0 a 1 é fixo por janela. */
export function litByCpu(rank: number, cpuUsage: number): boolean {
  const share = 0.15 + 0.6 * Math.min(1, Math.max(0, cpuUsage / 100))
  return rank < share
}

/** Converte bytes/s de rede (download + upload) num nível de trânsito de 0 (calmo, < 20 KB/s) a 1 (intenso, ≥ 12 MB/s). */
export function networkTrafficLevel(bytesPerSec: number | null | undefined): number {
  if (bytesPerSec == null || !Number.isFinite(bytesPerSec) || bytesPerSec <= 20_000) return 0
  const min = 20_000
  const max = 12_000_000
  return Math.min(1, Math.max(0, Math.log10(bytesPerSec / min) / Math.log10(max / min)))
}

/** Resumo das sessões de agentes de IA para sinalização ambiental na cidade. */
export function agentActivity(agents: readonly { state: string }[] | null | undefined): CityAgentState {
  if (!agents?.length) return 'idle'
  if (agents.some((a) => a.state === 'working')) return 'working'
  if (agents.some((a) => a.state === 'waiting')) return 'waiting'
  return 'idle'
}

// ——— OVNI (easter egg muito raro, qualquer paisagem, só à noite) ———

/** A cada quantos segundos de noite ativa acontece um sorteio. */
export const UFO_CHECK_SECONDS = 600
/**
 * Chance por sorteio: 0,4% a cada 10 min ≈ 1 aparição a cada ~42 h de noite fechada, ou seja, a cada 4 ou 5 noites
 * inteiras com o Mac ligado (1 ou 2 por semana). Com 2,5% saía quase toda noite, e o círculo no trigo (30 h depois
 * de cada visita) ficava sempre lá.
 */
export const UFO_CHANCE = 0.004

export function shouldSpawnUfo(rand: () => number = Math.random): boolean {
  return rand() < UFO_CHANCE
}

export interface Ufo {
  id: number
  /** Onde paira (px). */
  x: number
  y: number
  /** Entra pela esquerda ou pela direita. */
  fromLeft: boolean
  /** Sai disparado para cima, para a esquerda ou para a direita. */
  exit: 'up' | 'left' | 'right'
}

export function makeUfo(id: number, width: number, height: number, rand: () => number = Math.random): Ufo {
  const r = rand()
  return {
    id,
    x: width * (0.18 + rand() * 0.64),
    y: height * (0.26 + rand() * 0.24),
    fromLeft: rand() < 0.5,
    exit: r < 0.4 ? 'up' : r < 0.7 ? 'left' : 'right',
  }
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

/** `far`: fogos ao longe (fora da cidade), menores e mais perto do horizonte. */
export function makeBurst(id: number, width: number, height: number, rand = Math.random, far = false): Burst {
  const count = 18 + Math.floor(rand() * 10)
  return {
    id,
    x: width * (0.1 + rand() * 0.8),
    y: height * (far ? 0.24 + rand() * 0.2 : 0.12 + rand() * 0.3),
    color: FIREWORK_COLORS[Math.floor(rand() * FIREWORK_COLORS.length)]!,
    radius: far ? 34 + rand() * 40 : 60 + rand() * 70,
    sparks: Array.from({ length: count }, (_, k) => (360 / count) * k + rand() * 6),
  }
}

// ——— Montanhas ———

/** Onde fica a cabana (camada da frente). */
export const MOUNTAIN_CABIN_X = 470

// ——— Colinas: campos em retalhos, estrada e fazenda ———

export type Crop = 'grass' | 'meadow' | 'wheat' | 'plough' | 'bloom'
const CROPS: readonly Crop[] = ['grass', 'meadow', 'wheat', 'plough', 'bloom']
/** Sorteio com peso: pasto e prado são a maioria, as faixas de flor são raras. */
const CROP_BAG: readonly Crop[] = ['grass', 'grass', 'grass', 'meadow', 'meadow', 'meadow', 'wheat', 'wheat', 'plough', 'plough', 'bloom']

/** Cor de cada cultura por estação: na primavera o trigo vira faixa de papoula e as flores, de lavanda; abóbora no outono. */
export const CROP_COLORS: Record<Season, Record<Crop, string>> = {
  spring: { grass: '#7fb35a', meadow: '#5f9a4c', wheat: '#d0574a', plough: '#8a6a4a', bloom: '#9a7fd0' },
  summer: { grass: '#76a64e', meadow: '#4f8a40', wheat: '#dcb95a', plough: '#a37b4f', bloom: '#8f7cc4' },
  autumn: { grass: '#93a052', meadow: '#6f7a3c', wheat: '#c9a368', plough: '#7a5638', bloom: '#c7793a' },
  winter: { grass: '#7d8b74', meadow: '#66735f', wheat: '#9b937c', plough: '#5e5550', bloom: '#7f8576' },
}

export interface FieldPatch {
  layer: 0 | 1 | 2
  crop: Crop
  d: string
}

/** Faixas abaixo da crista de cada camada (distância do topo) e largura dos lotes; a da frente para antes da faixa de texto. */
const FIELD_ROWS = [
  { offsets: [0.5, 14, 28, 46, 70], width: [60, 130], slant: 10 },
  { offsets: [0.5, 18, 38, 62, 90], width: [80, 160], slant: 16 },
  { offsets: [0.5, 22, 44], width: [110, 210], slant: 24 },
] as const

const r1 = (n: number) => Math.round(n * 10) / 10
const hillY = (layer: 0 | 1 | 2, x: number, offset: number) =>
  (groundY('hills', layer, Math.min(BOX.width, Math.max(0, x))) ?? 0) + offset

/** Lote entre duas faixas, seguindo a curva da colina, com divisas inclinadas. */
function patchPath(layer: 0 | 1 | 2, xa: number, xb: number, slantA: number, slantB: number, top: number, bottom: number) {
  const pts: [number, number][] = []
  for (let x = xa; x < xb; x += 16) pts.push([x, hillY(layer, x, top)])
  pts.push([xb, hillY(layer, xb, top)])
  const [xb2, xa2] = [xb + slantB, xa + slantA]
  for (let x = xb2; x > xa2; x -= 16) pts.push([x, hillY(layer, x, bottom)])
  pts.push([xa2, hillY(layer, xa2, bottom)])
  return `M${pts.map(([x, y]) => `${r1(x)} ${r1(y)}`).join(' L')} Z`
}

/** Colcha de lotes nas três camadas das colinas; vizinhos na mesma faixa nunca repetem a cultura. */
export function makeHillFields(rand: () => number = seeded(31)): FieldPatch[] {
  const patches: FieldPatch[] = []
  FIELD_ROWS.forEach((row, layer) => {
    for (let r = 0; r < row.offsets.length - 1; r++) {
      let xa = -rand() * row.width[0]
      let slantA = (rand() * 2 - 1) * row.slant
      let prev: Crop | null = null
      while (xa < BOX.width) {
        const xb = xa + row.width[0] + rand() * (row.width[1] - row.width[0])
        const slantB = (rand() * 2 - 1) * row.slant
        let crop = CROP_BAG[Math.floor(rand() * CROP_BAG.length)]!
        if (crop === prev) crop = CROPS[(CROPS.indexOf(crop) + 1) % CROPS.length]!
        prev = crop
        const l = layer as 0 | 1 | 2
        patches.push({ layer: l, crop, d: patchPath(l, xa, xb, slantA, slantB, row.offsets[r]!, row.offsets[r + 1]!) })
        xa = xb
        slantA = slantB
      }
    }
  })
  return patches
}

/** Onde fica a fazenda: celeiro e casa na crista da colina do meio, no fim da estrada. */
export const HILL_FARM_X = 900

/** Casa de campo rústica no Campo: na camada do meio, à esquerda, atrás da cerca. */
export const FIELD_HOUSE_X = 470
/** Escala do desenho da casa (o clique usa a mesma caixa). */
export const FIELD_HOUSE_SCALE = 1.9

/** Estrada de terra subindo a encosta do meio até a fazenda: desce da crista aos poucos para a frente. */
export function hillRoadPoints(from = 540, to = HILL_FARM_X - 18, depth = 44): { x: number; y: number }[] {
  return Array.from({ length: 25 }, (_, k) => {
    const t = k / 24
    const x = from + (to - from) * t
    // Começa fundo na encosta e chega à crista com uma curva em S suave
    const offset = depth * (1 - t) ** 1.6 + Math.sin(t * Math.PI * 2) * 4 * (1 - t) + 1
    return { x: r1(x), y: r1(hillY(1, x, offset)) }
  })
}

export function hillRoad(from?: number, to?: number, depth?: number): string {
  return `M${hillRoadPoints(from, to, depth)
    .map((p) => `${p.x} ${p.y}`)
    .join(' L')}`
}

/** Quantos veículos cabem na estrada ao mesmo tempo, pelo tráfego da rede (0 a 1). */
export function roadVehicleLimit(traffic: number | null | undefined): number {
  return 1 + Math.round(Math.min(1, Math.max(0, traffic ?? 0.25)) * 3)
}

/** Trajeto do trator arando uma faixa da colina da frente, logo abaixo da crista. */
export function tractorPath(from = 560, to = 760, offset = 9): { x: number; y: number }[] {
  return Array.from({ length: 21 }, (_, k) => {
    const x = from + ((to - from) * k) / 20
    return { x: r1(x), y: r1(hillY(2, x, offset)) }
  })
}

/** Comprimento de uma linha de pontos (para o rastro de terra arada acompanhar o trator). */
export function polylineLength(points: readonly { x: number; y: number }[]): number {
  let total = 0
  for (let i = 1; i < points.length; i++) total += Math.hypot(points[i]!.x - points[i - 1]!.x, points[i]!.y - points[i - 1]!.y)
  return total
}

/** Viaduto de pedra no vale da colina do meio: tabuleiro em `deck`, pilares e arcos até o chão. */
export interface Viaduct {
  deck: number
  left: number
  right: number
  /** Onde a colina já esconde o trem inteiro (crista mais alta que o trem), de cada lado. */
  hideLeft: number
  hideRight: number
  /** Arcos: centro, raio e chão embaixo. */
  arches: { x: number; r: number; ground: number }[]
  /** Contorno do corpo de pedra, do tabuleiro até o chão. */
  wall: string
}

export function hillViaduct(deck = 104, span = 26, trainHeight = 13): Viaduct {
  const ground = (x: number) => groundY('hills', 1, x)!
  let left = 300
  while (left < 640 && ground(left) <= deck) left += 2
  let right = 960
  while (right > 640 && ground(right) <= deck) right -= 2
  let hideLeft = left
  while (hideLeft > 0 && ground(hideLeft) > deck - trainHeight) hideLeft -= 2
  let hideRight = right
  while (hideRight < 1440 && ground(hideRight) > deck - trainHeight) hideRight += 2
  const pts: string[] = []
  for (let x = right; x >= left; x -= 8) pts.push(`${r1(x)} ${r1(ground(x) + 2)}`)
  pts.push(`${r1(left)} ${r1(ground(left) + 2)}`)
  const wall = `M${left} ${deck} L${right} ${deck} L${pts.join(' L')} Z`
  const arches: Viaduct['arches'] = []
  const count = Math.floor((right - left) / span)
  const start = left + (right - left - count * span) / 2
  for (let k = 0; k < count; k++) {
    const x = start + span * (k + 0.5)
    const g = ground(x)
    // Nas pontas, onde o vão é raso, o arco encolhe para caber; abaixo de 3 vira pilar maciço
    const r = Math.min(span * 0.4, g - deck - 6)
    if (r >= 3) arches.push({ x: r1(x), r: r1(r), ground: r1(g + 2) })
  }
  return { deck, left, right, hideLeft, hideRight, arches, wall }
}
