// Paisagens do rodapé do céu. Todas desenhadas numa caixa de 1440×340 (esticada na largura da tela),
// em três camadas do fundo para a frente, pintadas com as cores `mountains` da paleta.
// A camada da frente sempre cobre pelo menos ~140 px de baixo, onde fica a faixa de informações.
import { seeded } from './geometry'

export const BOX = { width: 1440, height: 340 } as const

export const LANDSCAPES = ['mountains', 'hills', 'dunes', 'sea', 'city', 'forest', 'lake', 'field', 'station', 'glacier'] as const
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
  station: 'Estação',
  glacier: 'Glaciar',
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

// ——— Glaciar: picos de gelo serrilhados ao fundo, a cordilheira da costa no meio (com a língua do glaciar
// descendo pelo vale entre x ≈ 550 e 1020) e o mar na frente, com uma faixa de gelo costeiro no alto. ———
export const GLACIER_POINTS: readonly (readonly Point[])[] = [
  [
    [0, 100], [28, 84], [52, 92], [84, 64], [108, 48], [128, 62], [150, 56], [176, 76], [204, 66], [230, 88],
    [262, 94], [292, 70], [318, 52], [336, 40], [356, 26], [376, 42], [398, 50], [420, 68], [446, 58], [472, 80],
    [506, 92], [540, 78], [572, 62], [600, 70], [628, 54], [660, 42], [690, 30], [714, 46], [740, 62], [772, 74],
    [805, 88], [840, 96], [872, 84], [900, 66], [928, 48], [956, 24], [980, 38], [1002, 52], [1026, 46], [1052, 66],
    [1084, 84], [1112, 72], [1140, 60], [1166, 70], [1192, 52], [1214, 40], [1238, 54], [1262, 66], [1290, 56],
    [1318, 78], [1346, 88], [1374, 70], [1400, 60], [1424, 72], [1440, 78],
  ],
  [
    [0, 140], [40, 126], [70, 112], [95, 122], [130, 104], [160, 118], [200, 128], [235, 110], [262, 96],
    [290, 114], [330, 130], [370, 118], [400, 104], [430, 120], [470, 134], [510, 126], [545, 140], [600, 148],
    [680, 152], [760, 150], [860, 150], [960, 148], [1020, 138], [1050, 120], [1078, 104], [1105, 118], [1140, 130],
    [1175, 114], [1205, 100], [1232, 114], [1270, 128], [1310, 110], [1345, 96], [1372, 112], [1405, 126], [1440, 118],
  ],
  [
    [0, 196], [160, 190], [340, 194], [520, 190], [700, 195], [880, 191], [1060, 196], [1240, 190], [1440, 194],
  ],
]
/** Base de pesquisa no gelo costeiro (o alto da camada da frente; abaixo dele é mar). */
export const GLACIER_BASE_X = 1150
/** Língua do glaciar: desce do vale entre os picos e termina numa parede de gelo sobre o gelo da frente. */
export const GLACIER_TONGUE = {
  /** Borda esquerda e direita, da ponta no vale entre os picos (y = 84) até o gelo da frente (y = 200). */
  left: [[836, 84], [790, 96], [740, 114], [680, 136], [612, 160], [566, 182], [548, 200]],
  right: [[836, 84], [884, 96], [930, 116], [972, 140], [1000, 164], [1016, 184], [1024, 200]],
} as const

// ——— Montanhas: cristas irregulares, com ombros e entalhes entre os picos ———
// Os picos (420,40) e (700,60) do fundo seguram o teleférico; a encosta 690→860 do meio leva a trilha.
const MOUNTAIN_POINTS: readonly (readonly Point[])[] = [
  [
    [0, 118], [60, 104], [95, 96], [140, 70], [165, 80], [190, 76], [260, 110], [310, 92], [345, 98], [390, 58],
    [420, 40], [440, 52], [470, 60], [500, 82], [560, 100], [610, 84], [650, 74], [700, 60], [730, 72], [760, 80],
    [800, 104], [860, 120], [910, 96], [950, 82], [985, 66], [1010, 50], [1035, 64], [1070, 72], [1120, 96],
    [1180, 105], [1230, 90], [1270, 84], [1310, 70], [1340, 82], [1390, 92], [1440, 100],
  ],
  [
    [0, 140], [50, 126], [90, 118], [130, 104], [180, 90], [205, 98], [235, 102], [280, 120], [330, 130], [380, 112],
    [420, 100], [455, 90], [480, 80], [500, 75], [525, 86], [560, 94], [600, 112], [690, 135], [750, 118], [790, 112],
    [820, 100], [860, 95], [890, 104], [930, 112], [980, 128], [1040, 140], [1090, 122], [1130, 110], [1170, 102],
    [1220, 90], [1250, 100], [1290, 108], [1350, 116], [1400, 124], [1440, 130],
  ],
  [
    [0, 190], [80, 176], [150, 162], [220, 150], [300, 160], [380, 174], [460, 185], [540, 176], [620, 164], [720, 155],
    [800, 166], [880, 178], [980, 190], [1060, 178], [1130, 166], [1200, 160], [1300, 170], [1380, 180], [1440, 185],
  ],
]
const polyline = (points: readonly Point[]) => points.map(([x, y], i) => `${i ? 'L' : 'M'}${x} ${y}`).join(' ')
export const MOUNTAIN_PATHS = MOUNTAIN_POINTS.map(polyline) as unknown as readonly [string, string, string]

/** Morros atrás do lago: o desenho antigo das montanhas, mais suave. */
export const LAKE_HILL_POINTS: readonly (readonly Point[])[] = [
  [[0, 120], [140, 70], [260, 110], [420, 40], [560, 100], [700, 60], [860, 120], [1010, 50], [1180, 105], [1310, 70], [1440, 100]],
  [[0, 140], [180, 90], [330, 130], [500, 75], [690, 135], [860, 95], [1040, 140], [1220, 90], [1440, 130]],
]
export const LAKE_HILL_PATHS = LAKE_HILL_POINTS.map(polyline)

/**
 * Faces na sombra (luz vinda da esquerda): de cada pico desce pela crista até o vale à direita
 * e fecha com uma aresta inclinada saindo do pico, como facetas de rocha.
 */
export function mountainShadePath(points: readonly Point[], bottom: number = BOX.height): string {
  const r1 = (n: number) => Math.round(n * 10) / 10
  let d = ''
  for (let i = 1; i < points.length - 1; i++) {
    const [px, py] = points[i]!
    if (!(py < points[i - 1]![1] && py < points[i + 1]![1])) continue
    let j = i + 1
    while (j < points.length - 1 && points[j + 1]![1] > points[j]![1]) j++
    const [vx, vy] = points[j]!
    if (vy - py < 10) continue
    const ridge = points.slice(i, j + 1).map(([x, y]) => `${x} ${y}`)
    d += `M${ridge.join(' L')} L${r1(vx - (vx - px) * 0.15)} ${bottom} L${r1(px + (vx - px) * 0.3)} ${bottom} Z `
  }
  return d.trim()
}

/** Pontos do topo de cada camada (fundo, meio, frente), para pôr coisas no chão. Mar, lago, cidade e floresta não têm. */
export const LAYER_POINTS: Partial<Record<Landscape, readonly (readonly Point[])[]>> = {
  mountains: MOUNTAIN_POINTS,
  // Colinas altas o bastante para a colcha de lotes terminar acima da faixa de texto.
  hills: [
    [[0, 92], [240, 52], [520, 87], [800, 42], [1100, 82], [1440, 57]],
    [[0, 128], [300, 83], [640, 123], [960, 88], [1260, 118], [1440, 98]],
    [[0, 157], [360, 122], [760, 152], [1120, 122], [1440, 147]],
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
  glacier: GLACIER_POINTS,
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
export type WindowTone = 'warm' | 'soft' | 'cool'

export interface CityWindow {
  x: number
  y: number
  width: number
  height: number
  layer: 0 | 1 | 2
  /** Posição `x` do prédio ao qual a janela pertence. */
  blockX: number
  tone: WindowTone
  /** Acesa à noite. */
  lit: boolean
  /** Algumas acendem e apagam devagar: período em segundos, ou 0. */
  period: number
  delay: number
  /** Posição fixa de 0 a 1: com a CPU, acendem as de rank menor primeiro. */
  rank: number
}

export interface CityBeacon {
  x: number
  y: number
  layer: 0 | 1
  period: number
  delay: number
}

export interface CityBlock {
  x: number
  w: number
  top: number
  /** Topo onde toda a largura `w` já é maciça (abaixo de chanfros/telhados). */
  bodyTop: number
}

export const WINDOW_SIZE = { width: 5, height: 7 } as const
/** Centro horizontal da estação do trem elevado, onde a camada da frente abre uma esplanada baixa. */
export const CITY_STATION_X = 540

interface SkylineSpec {
  layer: 0 | 1 | 2
  minW: number
  maxW: number
  minTop: number
  maxTop: number
  baseY: number
  gapChance: number
  gapRange: readonly [number, number]
  allowSpires: boolean
}

function skyline(rand: () => number, spec: SkylineSpec, beacons: CityBeacon[]) {
  const blocks: CityBlock[] = []
  let d = `M0 ${H}`
  let x = 0

  const canPlaceBeacon = (bx: number) =>
    bx > 18 && bx < W - 18 && beacons.every((b) => Math.abs(b.x - bx) >= 95)

  const addBeacon = (bx: number, by: number) => {
    if (spec.layer === 2 || !canPlaceBeacon(bx)) return
    beacons.push({
      x: r1(bx),
      y: r1(by),
      layer: spec.layer,
      period: r1(2.4 + rand() * 2.2),
      delay: r1(rand() * 5),
    })
  }

  while (x < W) {
    const rawW = Math.round(spec.minW + rand() * (spec.maxW - spec.minW))
    const remaining = W - x
    const w = remaining < spec.minW + 14 ? remaining : Math.min(rawW, remaining)

    const inStationPlaza = spec.layer === 2 && x + w > CITY_STATION_X - 88 && x < CITY_STATION_X + 88
    const minTop = inStationPlaza ? 188 : spec.minTop
    const maxTop = inStationPlaza ? 196 : spec.maxTop
    const top = Math.round(minTop + rand() * (maxTop - minTop))
    const tall = !inStationPlaza && top < spec.minTop + (spec.maxTop - spec.minTop) * 0.58
    const roll = inStationPlaza ? 0.95 : rand()

    let bodyTop = top
    if (spec.allowSpires && tall && w >= 38 && roll < 0.22) {
      // Art déco escalonado, opcionalmente com agulha e luz de aviso
      const step1 = Math.round(7 + rand() * 6)
      const inset1 = Math.max(5, Math.round(w * 0.2))
      bodyTop = Math.min(spec.baseY - 8, top + step1)
      d += ` L${x} ${bodyTop} L${x + inset1} ${bodyTop} L${x + inset1} ${top}`
      if (w >= 52 && rand() < 0.65) {
        const inset2 = Math.max(inset1 + 4, Math.round(w * 0.36))
        const crownTop = top - Math.round(5 + rand() * 5)
        const cx = r1(x + w / 2)
        const spireTop = crownTop - Math.round(14 + rand() * 10)
        d += ` L${x + inset2} ${top} L${x + inset2} ${crownTop} L${r1(cx - 0.9)} ${crownTop} L${r1(cx - 0.6)} ${spireTop} L${r1(cx + 0.6)} ${spireTop} L${r1(cx + 0.9)} ${crownTop} L${x + w - inset2} ${crownTop} L${x + w - inset2} ${top}`
        addBeacon(cx, spireTop)
      }
      d += ` L${x + w - inset1} ${top} L${x + w - inset1} ${bodyTop} L${x + w} ${bodyTop}`
    } else if (spec.allowSpires && tall && w >= 28 && roll < 0.4) {
      // Topo reto com casa de máquinas e antena fina
      const ax = r1(x + Math.round(w * (0.32 + rand() * 0.36)))
      const mastH = Math.round(14 + rand() * 12)
      const baseHalf = 3
      d += ` L${x} ${top} L${r1(ax - baseHalf)} ${top} L${r1(ax - baseHalf)} ${top - 4} L${r1(ax - 0.8)} ${top - 4} L${r1(ax - 0.6)} ${top - mastH} L${r1(ax + 0.6)} ${top - mastH} L${r1(ax + 0.8)} ${top - 4} L${r1(ax + baseHalf)} ${top - 4} L${r1(ax + baseHalf)} ${top} L${x + w} ${top}`
      addBeacon(ax, top - mastH)
    } else if (w >= 32 && roll < 0.56) {
      // Chanfro diagonal moderno
      const maxDrop = Math.max(4, Math.min(spec.layer === 2 ? 7 : 13, spec.baseY - top - 6))
      const drop = Math.round(4 + rand() * (maxDrop - 4))
      bodyTop = top + drop
      if (rand() < 0.5) d += ` L${x} ${top} L${x + w} ${bodyTop}`
      else d += ` L${x} ${bodyTop} L${x + w} ${top}`
    } else if (w >= 34 && roll < 0.7) {
      // Duas águas / topo piramidal
      const maxRise = Math.max(4, Math.min(spec.layer === 2 ? 6 : 10, spec.baseY - top - 6))
      const rise = Math.round(4 + rand() * (maxRise - 4))
      bodyTop = top + rise
      d += ` L${x} ${bodyTop} L${r1(x + w / 2)} ${top} L${x + w} ${bodyTop}`
    } else if (w >= 42 && roll < 0.86) {
      // Caixa-d'água / casa de máquinas no terraço
      const boxW = Math.min(w - 14, Math.round(8 + rand() * 10))
      const boxH = Math.round(4 + rand() * 4)
      const bx = x + Math.round(5 + rand() * (w - boxW - 10))
      d += ` L${x} ${top} L${bx} ${top} L${bx} ${top - boxH} L${bx + boxW} ${top - boxH} L${bx + boxW} ${top} L${x + w} ${top}`
    } else {
      // Topo reto limpo (ou leve degrau central nos prédios largos da frente)
      if (spec.layer === 2 && w >= 80 && rand() < 0.45) {
        const inset = Math.round(w * 0.22)
        bodyTop = Math.min(spec.baseY - 4, top + 5)
        d += ` L${x} ${bodyTop} L${x + inset} ${bodyTop} L${x + inset} ${top} L${x + w - inset} ${top} L${x + w - inset} ${bodyTop} L${x + w} ${bodyTop}`
      } else {
        d += ` L${x} ${top} L${x + w} ${top}`
      }
    }

    blocks.push({ x, w, top, bodyTop })
    x += w

    // Vão / rua entre prédios (sem abrir fresta colada na borda direita)
    if (x < W - spec.minW && rand() < spec.gapChance) {
      const gap = Math.round(spec.gapRange[0] + rand() * (spec.gapRange[1] - spec.gapRange[0]))
      if (x + gap < W - spec.minW) {
        d += ` L${x} ${spec.baseY} L${x + gap} ${spec.baseY}`
        x += gap
      }
    }
  }

  return { blocks, d: `${d} L${W} ${H} Z` }
}

interface WindowGridSpec {
  layer: 0 | 1 | 2
  width: number
  height: number
  padX: number
  padTop: number
  stepX: number
  stepY: number
  maxY: (b: CityBlock) => number
  litChance: number
  blinkChance: number
}

function pickTone(rand: () => number, officeBuilding: boolean): WindowTone {
  const r = rand()
  if (officeBuilding) return r < 0.52 ? 'soft' : r < 0.78 ? 'cool' : 'warm'
  return r < 0.76 ? 'warm' : r < 0.93 ? 'soft' : 'cool'
}

export function makeCity() {
  const rand = seeded(1789)
  const beacons: CityBeacon[] = []

  const back = skyline(rand, {
    layer: 0, minW: 26, maxW: 62, minTop: 52, maxTop: 132, baseY: 186,
    gapChance: 0.36, gapRange: [3, 9], allowSpires: true,
  }, beacons)

  const mid = skyline(rand, {
    layer: 1, minW: 38, maxW: 86, minTop: 94, maxTop: 162, baseY: 196,
    gapChance: 0.42, gapRange: [4, 12], allowSpires: true,
  }, beacons)

  const front = skyline(rand, {
    layer: 2, minW: 54, maxW: 122, minTop: 164, maxTop: 192, baseY: 204,
    gapChance: 0.38, gapRange: [5, 13], allowSpires: false,
  }, beacons)

  const windows: CityWindow[] = []
  const grids: readonly [CityBlock[], WindowGridSpec][] = [
    [back.blocks, {
      layer: 0, width: 3, height: 4.5, padX: 5, padTop: 7, stepX: 9, stepY: 11,
      maxY: () => 160, litChance: 0.3, blinkChance: 0.04,
    }],
    [mid.blocks, {
      layer: 1, width: WINDOW_SIZE.width, height: WINDOW_SIZE.height, padX: 6, padTop: 8, stepX: 12, stepY: 14,
      maxY: () => 194, litChance: 0.38, blinkChance: 0.07,
    }],
    [front.blocks, {
      layer: 2, width: 6, height: 8, padX: 9, padTop: 9, stepX: 16, stepY: 16,
      maxY: (b) => Math.min(b.bodyTop + 36, 224), litChance: 0.26, blinkChance: 0.05,
    }],
  ]

  for (const [blocks, g] of grids) {
    for (const b of blocks) {
      const office = rand() < 0.34
      const limitY = g.maxY(b)
      for (let x = b.x + g.padX; x + g.width <= b.x + b.w - g.padX + 1; x += g.stepX) {
        for (let y = b.bodyTop + g.padTop; y + g.height <= limitY; y += g.stepY) {
          const lit = rand() < g.litChance
          const blink = rand() < g.blinkChance
          const rank = (Math.sin(windows.length * 12.9898) * 43758.5453) % 1
          windows.push({
            x,
            y,
            width: g.width,
            height: g.height,
            layer: g.layer,
            blockX: b.x,
            tone: pickTone(rand, office),
            lit,
            period: blink ? Math.round(40 + rand() * 80) : 0,
            delay: Math.round(rand() * 120),
            rank: Math.abs(rank),
          })
        }
      }
    }
  }

  return {
    layers: [back.d, mid.d, front.d] as const,
    blocks: [back.blocks, mid.blocks, front.blocks] as const,
    windows,
    beacons,
  }
}

// ——— Floresta: terreno ondulado, pinheiros de três andares e clareiras ———
export const FOREST_TOWER_X = 1082
export const FOREST_CABIN_X = 372
export const FOREST_CAMPFIRE_X = 426

/** Altura base (y) do solo em cada camada da floresta: ondulada, com pico à direita (torre) e clareira à esquerda (cabana). */
export function forestGroundY(layer: 0 | 1 | 2, x: number): number {
  const t = x / W
  if (layer === 0) {
    // Morro alto perto da torre (x ≈ 1082), vale suave no meio
    const ridge = 146 - 16 * Math.sin(t * Math.PI * 2.1 + 0.3) - 18 * Math.exp(-(((x - FOREST_TOWER_X) / 190) ** 2))
    return r1(ridge)
  }
  if (layer === 1) {
    // Clareira estável perto da cabana (x ≈ 372..440), encostas subindo nas pontas
    const ridge = 176 - 12 * Math.cos(t * Math.PI * 2.4 - 0.5) + 8 * Math.exp(-(((x - 395) / 140) ** 2))
    return r1(ridge)
  }
  // Camada da frente: sempre <= 204 para manter a faixa de texto livre (<= 207 nos testes)
  const ridge = 197 - 8 * Math.sin(t * Math.PI * 2.2 + 0.8) + 5 * Math.exp(-(((x - 395) / 150) ** 2))
  return r1(Math.min(203, ridge))
}

function pine(x: number, base: number, h: number, w: number) {
  const p = (dx: number, dy: number) => `${r1(x + dx)} ${r1(base - dy)}`
  return (
    `M${p(-w / 2, 0)} L${p(-w * 0.22, h * 0.34)} L${p(-w * 0.42, h * 0.34)} ` +
    `L${p(-w * 0.16, h * 0.68)} L${p(-w * 0.32, h * 0.68)} L${p(0, h)} ` +
    `L${p(w * 0.32, h * 0.68)} L${p(w * 0.16, h * 0.68)} L${p(w * 0.42, h * 0.34)} ` +
    `L${p(w * 0.22, h * 0.34)} L${p(w / 2, 0)} Z`
  )
}

function treeRow(
  rand: () => number,
  layer: 0 | 1 | 2,
  h: [number, number],
  w: [number, number],
  step: [number, number],
  clearing?: { from: number; to: number; mode: 'skip' | 'low' },
) {
  const groundPts: Point[] = []
  for (let x = 0; x <= W; x += 40) groundPts.push([x, forestGroundY(layer, x)])
  let d = `M${groundPts.map(([gx, gy]) => `${gx} ${gy}`).join(' L')} L${W} ${H} L0 ${H} Z`
  for (let x = -10; x < W + 20; x += step[0] + rand() * (step[1] - step[0])) {
    const inClearing = clearing && x >= clearing.from && x <= clearing.to
    if (inClearing && clearing.mode === 'skip') continue
    const scale = inClearing && clearing.mode === 'low' ? 0.46 : 1
    const base = Math.min(205, forestGroundY(layer, Math.max(0, Math.min(W, x))) + 2)
    const th = (h[0] + rand() * (h[1] - h[0])) * scale
    const tw = (w[0] + rand() * (w[1] - w[0])) * (0.65 + 0.35 * scale)
    d += ` ${pine(x, base, th, tw)}`
  }
  return d
}

export function makeForest() {
  const rand = seeded(2024)
  return [
    treeRow(rand, 0, [28, 56], [20, 32], [11, 19], { from: FOREST_TOWER_X - 24, to: FOREST_TOWER_X + 24, mode: 'skip' }),
    treeRow(rand, 1, [42, 78], [26, 42], [17, 27], { from: 325, to: 465, mode: 'skip' }),
    treeRow(rand, 2, [52, 92], [32, 48], [24, 38], { from: 295, to: 495, mode: 'low' }),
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

// ——— Estação Central: skyline urbano em 3 níveis preparado para 3 linhas de trem ———
export const STATION_BULLET_Y = 136
export const STATION_METRO_Y = 186
export const STATION_FREIGHT_Y = 236
export const STATION_HUB_X = 720
export const STATION_CROSSING_X = 1045

export function makeStation() {
  const rand = seeded(777)
  const beacons: CityBeacon[] = []

  // Fundo: prédios urbanos variados para emoldurar o viaduto do trem-bala
  const back = skyline(rand, {
    layer: 0, minW: 30, maxW: 68, minTop: 70, maxTop: 144, baseY: 184,
    gapChance: 0.34, gapRange: [4, 10], allowSpires: true,
  }, beacons)

  // Meio: prédios baixos só nas pontas, deixando o centro amplo (x = 460..980) livre para a grande Estação Central
  let midD = `M0 194 L${W} 194 L${W} ${H} L0 ${H} Z`
  for (let x = 0; x < W; ) {
    const w = Math.round(36 + rand() * 44)
    if (x + w > 450 && x < 990) {
      x = 990
      continue
    }
    const top = Math.round(146 + rand() * 34)
    midD += ` M${x} 196 L${x} ${top} L${x + w} ${top} L${x + w} 196 Z`
    x += w + Math.round(4 + rand() * 8)
  }

  // Frente: aterro/esplanada ferroviária plana (<= 204 para respeitar a faixa de informações)
  const frontD = `M0 203 L${W} 203 L${W} ${H} L0 ${H} Z`

  // Janelas dos prédios de fundo (acendem à noite e reagem à CPU)
  const windows: CityWindow[] = []
  for (const b of back.blocks) {
    const office = rand() < 0.4
    for (let x = b.x + 6; x + 3.2 <= b.x + b.w - 6; x += 9.5) {
      for (let y = b.bodyTop + 7; y + 4.5 <= Math.min(168, b.bodyTop + 72); y += 11) {
        const rank = Math.abs((Math.sin(windows.length * 12.9898) * 43758.5453) % 1)
        windows.push({
          x,
          y,
          width: 3.2,
          height: 4.4,
          layer: 0,
          blockX: b.x,
          tone: pickTone(rand, office),
          lit: rand() < 0.36,
          period: rand() < 0.05 ? Math.round(45 + rand() * 70) : 0,
          delay: Math.round(rand() * 120),
          rank,
        })
      }
    }
  }

  return {
    layers: [back.d, midD, frontD] as const,
    windows,
    beacons,
  }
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
    case 'station':
      return makeStation().layers
    case 'glacier':
      return [close(polyline(GLACIER_POINTS[0]!)), close(polyline(GLACIER_POINTS[1]!)), smoothLayer(GLACIER_POINTS[2]!)]
    case 'forest':
      return makeForest()
    case 'sea':
    case 'lake':
      return null
  }
}
