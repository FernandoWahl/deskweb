// Arco do céu do design: em 1440×900, centro (720, 700) e raio 600; montanhas com 300 px na base.

export interface Arc {
  cx: number
  baseY: number
  radius: number
}

export function arcFor(width: number, height: number): Arc {
  const baseY = height - 200
  const radius = Math.max(100, Math.min((width * 600) / 1440, baseY - 100))
  return { cx: width / 2, baseY, radius }
}

/** Ponto no arco: 0 = nascente (esquerda), 1 = poente (direita). */
export function pointOnArc(arc: Arc, fraction: number): { x: number; y: number } {
  const t = Math.min(1, Math.max(0, fraction)) * Math.PI
  return { x: arc.cx - arc.radius * Math.cos(t), y: arc.baseY - arc.radius * Math.sin(t) }
}

export function arcPath(arc: Arc): string {
  const { cx, baseY, radius } = arc
  return `M${cx - radius} ${baseY} A${radius} ${radius} 0 0 1 ${cx + radius} ${baseY}`
}

/**
 * Deslocamento do disco de sombra da lua (técnica do design: disco claro + disco escuro deslocado).
 * Iluminação 0 → sombra cobre tudo; 1 → sombra fora do disco. No hemisfério sul a lua crescente
 * fica iluminada à esquerda.
 */
export function moonShadowOffset(size: number, illumination: number, phaseAngle: number, latitude: number): number {
  const waxing = ((phaseAngle % 360) + 360) % 360 < 180
  const litOnRight = waxing === latitude >= 0
  const magnitude = Math.min(1, Math.max(0, illumination)) * size
  return litOnRight ? -magnitude : magnitude
}

/**
 * Cor aparente das estrelas pela temperatura (classe espectral), em RGB de corpo negro
 * (tabela de Mitchell Charity, "What color are the stars?"). `weight` = frequência entre as estrelas
 * visíveis a olho nu, puxada para as brancas como no céu real.
 */
export const STAR_COLORS = [
  { type: 'B', color: '#aabfff', weight: 0.1 }, // quentes, branco-azuladas
  { type: 'A', color: '#cad7ff', weight: 0.2 },
  { type: 'F', color: '#f8f7ff', weight: 0.3 },
  { type: 'G', color: '#fff4ea', weight: 0.2 },
  { type: 'K', color: '#ffd2a1', weight: 0.14 }, // frias, alaranjadas
  { type: 'M', color: '#ffbd6f', weight: 0.06 }, // mais frias, avermelhadas
] as const

/** Parcela das estrelas que às vezes dá uma piscada mais forte. */
export const FLICKER_SHARE = 0.12

export function seeded(start: number) {
  let seed = start
  return () => {
    seed = (seed * 16807) % 2147483647
    return seed / 2147483647
  }
}

function pickColor(r: number): string {
  let acc = 0
  for (const c of STAR_COLORS) {
    acc += c.weight
    if (r < acc) return c.color
  }
  return STAR_COLORS[STAR_COLORS.length - 1]!.color
}

/** Estrelas decorativas fixas. Posição e brilho usam a mesma semente do design; cor e piscada, outra. */
export function makeStars(count = 110) {
  const rand = seeded(7)
  const extra = seeded(4242)
  return Array.from({ length: count }, () => {
    const star = {
      x: rand() * 100,
      y: rand() * 62,
      size: rand() < 0.85 ? 1.5 : 2.5,
      opacity: 0.35 + rand() * 0.65,
      delay: rand() * 4,
    }
    const color = pickColor(extra())
    const flicker = extra() < FLICKER_SHARE
    return {
      ...star,
      color,
      flicker,
      /** Ciclo da piscada: 6–16 s, com início aleatório, para não piscarem juntas. */
      flickerDuration: 6 + extra() * 10,
      flickerDelay: extra() * 16,
    }
  })
}
