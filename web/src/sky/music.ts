// Onde as notas musicais saem nos prédios (Cidade e Estação): a janela mais alta de alguns prédios espalhados.

export interface MusicWindow {
  x: number
  y: number
  width: number
  /** `x` do prédio da janela. */
  blockX: number
}

/** A janela mais alta de cada prédio e, deles, `count` espalhados pela largura (da esquerda para a direita). */
export function musicSpots(windows: readonly MusicWindow[], count: number): { x: number; y: number }[] {
  const tops = new Map<number, { x: number; y: number }>()
  for (const w of windows) {
    const top = tops.get(w.blockX)
    if (!top || w.y < top.y) tops.set(w.blockX, { x: w.x + w.width / 2, y: w.y })
  }
  const list = [...tops.entries()].sort((a, b) => a[0] - b[0]).map(([, spot]) => spot)
  if (count <= 0) return []
  if (list.length <= count) return list
  return Array.from({ length: count }, (_, i) => list[Math.round(((i + 0.5) / count) * list.length - 0.5)]!)
}
