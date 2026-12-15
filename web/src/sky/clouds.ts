// Nuvens vetoriais, no mesmo traço chapado das paisagens: cada nuvem é um punhado de círculos (os "gomos")
// cortados numa base reta. O desenho sai de uma semente, então é o mesmo a cada render; só a cor muda.

export interface Puff {
  cx: number
  cy: number
  r: number
}

export type CloudKind = 'cumulus' | 'stratus'

/** Uma nuvem em coordenadas próprias: a base fica em y = 0 e o corpo sobe (y negativo). */
export interface CloudShape {
  kind: CloudKind
  puffs: Puff[]
  /** Caixa do desenho (viewBox), já com a base reta como limite de baixo. */
  box: { x: number; y: number; width: number; height: number }
}

export interface CloudSpec {
  shape: CloudShape
  /** 0 longe (pequena, pálida, lenta, perto do horizonte), 1 perto. */
  depth: number
  /** Altura na tela, em % do topo. */
  top: number
  /** Ponto da volta onde a nuvem começa (0 a 1). */
  offset: number
  /** Velocidade relativa: as de perto andam mais rápido. */
  speed: number
}

const round = (v: number) => Math.round(v * 10) / 10

function boxOf(puffs: Puff[]): CloudShape['box'] {
  const minX = Math.min(...puffs.map((p) => p.cx - p.r)) - 2
  const maxX = Math.max(...puffs.map((p) => p.cx + p.r)) + 2
  const minY = Math.min(...puffs.map((p) => p.cy - p.r)) - 2
  return { x: round(minX), y: round(minY), width: round(maxX - minX), height: round(-minY) }
}

/** Cúmulo: gomos maiores no meio (formato de sino), uma ou duas torres no alto e a base reta. */
export function cumulus(rand: () => number, width: number, height: number): CloudShape {
  const count = Math.max(4, Math.round(width / 40))
  const maxR = height / 1.5
  const puffs: Puff[] = []
  for (let k = 0; k < count; k++) {
    const t = k / (count - 1)
    const bell = Math.sin(Math.PI * (0.12 + 0.76 * t))
    const r = Math.min(maxR, height * (0.28 + 0.42 * bell) * (0.85 + 0.3 * rand()))
    // Centro baixo: boa parte do gomo fica abaixo da base e é cortada, o que deixa a base larga e reta.
    const x = (t + (rand() - 0.5) * 0.12) * width
    puffs.push({ cx: round(x), cy: round(-r * (0.3 + rand() * 0.2)), r: round(r) })
  }
  const towers = 1 + Math.floor(rand() * 2)
  for (let k = 0; k < towers; k++) {
    const r = height * (0.34 + rand() * 0.08)
    puffs.push({ cx: round(width * (0.3 + rand() * 0.4)), cy: round(-(height - r)), r: round(r) })
  }
  return { kind: 'cumulus', puffs, box: boxOf(puffs) }
}

/** Faixa achatada e comprida, de gomos baixos e parecidos (as nuvens de longe e do céu fechado). */
export function stratus(rand: () => number, width: number, height: number): CloudShape {
  const count = Math.max(6, Math.round(width / 26))
  const puffs: Puff[] = []
  for (let k = 0; k < count; k++) {
    const t = k / (count - 1)
    const taper = 0.35 + 0.65 * Math.sin(Math.PI * (0.08 + 0.84 * t))
    // Gomos largos e rasos: o raio é grande e só a calota de cima aparece acima da base.
    const rise = height * taper * (0.8 + 0.2 * rand())
    const r = height * (0.7 + rand() * 0.4)
    puffs.push({ cx: round(t * width), cy: round(r - rise), r: round(r) })
  }
  return { kind: 'stratus', puffs, box: boxOf(puffs) }
}

/**
 * O céu inteiro, sorteado uma vez. A ordem mistura longe e perto, para que pouca nuvem (os primeiros da
 * lista) já tenha profundidade; o desenho ordena pela profundidade.
 */
export function makeClouds(rand: () => number, count: number): CloudSpec[] {
  return Array.from({ length: count }, (_, i) => {
    const depth = (i % 3 === 0 ? 0.05 : i % 3 === 1 ? 0.75 : 0.4) + rand() * 0.25
    const near = Math.min(1, depth)
    const width = 130 + near * 230 + rand() * 60
    const height = 40 + near * 70 + rand() * 14
    const shape = near < 0.35 && rand() < 0.6 ? stratus(rand, width * 1.3, height * 0.55) : cumulus(rand, width, height)
    return {
      shape,
      depth: near,
      top: round(42 - near * 28 + rand() * 6),
      offset: round(rand() * 1000) / 1000,
      speed: round(0.55 + near * 0.75),
    }
  })
}

/** O SVG de cada gomo como path (um círculo), para juntar tudo num desenho só. */
export function puffsPath(puffs: Puff[], grow = 0, dy = 0): string {
  return puffs
    .map(({ cx, cy, r }) => {
      const radius = round(r + grow)
      const y = round(cy + dy)
      return `M${round(cx - radius)} ${y}a${radius} ${radius} 0 1 0 ${round(radius * 2)} 0a${radius} ${radius} 0 1 0 ${round(-radius * 2)} 0Z`
    })
    .join('')
}
