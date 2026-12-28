import type { WidgetGrid, WidgetPlacement } from '../deskweb/types'

/** As mesmas regras do app (WidgetGrid.swift): dentro da grade, fora dos quadros reservados, sem sobrepor. */

export interface Size {
  w: number
  h: number
}

export function overlaps(a: WidgetPlacement, b: WidgetPlacement): boolean {
  return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
}

export function fits(item: WidgetPlacement, others: WidgetPlacement[], grid: WidgetGrid): boolean {
  if (item.w <= 0 || item.h <= 0 || item.x < 0 || item.y < 0) return false
  if (item.x + item.w > grid.columns || item.y + item.h > grid.rows) return false
  if (grid.reserved && overlaps(item, grid.reserved)) return false
  return !others.some((other) => other.id !== item.id && overlaps(other, item))
}

/** Largura do quadro (app antigo, sem `cellWidth`: quadrado). */
export const widthOf = (grid: WidgetGrid) => grid.cellWidth ?? grid.cell

/** Retângulo em px de um widget (ou de um quadro, com w = h = 1). */
export function rectOf(item: Pick<WidgetPlacement, 'x' | 'y' | 'w' | 'h'>, grid: WidgetGrid) {
  const { cell, gapX, gapY } = grid
  const cellW = widthOf(grid)
  return {
    left: grid.originX + item.x * (cellW + gapX),
    top: grid.originY + item.y * (cell + gapY),
    width: item.w * cellW + (item.w - 1) * gapX,
    height: item.h * cell + (item.h - 1) * gapY,
  }
}

/** Deslocamento em px → deslocamento em quadros (arredonda para o quadro mais próximo). */
export function cellsFromPixels(dx: number, dy: number, grid: WidgetGrid): { dx: number; dy: number } {
  return { dx: Math.round(dx / (widthOf(grid) + grid.gapX)), dy: Math.round(dy / (grid.cell + grid.gapY)) }
}

const clamp = (value: number, min: number, max: number) => Math.min(max, Math.max(min, value))

/** Posição ao arrastar: anda em quadros e não sai da grade (a validade é checada à parte, com `fits`). */
export function moved(start: WidgetPlacement, dx: number, dy: number, grid: WidgetGrid): WidgetPlacement {
  const cells = cellsFromPixels(dx, dy, grid)
  return {
    ...start,
    x: clamp(start.x + cells.dx, 0, Math.max(0, grid.columns - start.w)),
    y: clamp(start.y + cells.dy, 0, Math.max(0, grid.rows - start.h)),
  }
}

/** Tamanho ao puxar o canto: entre o mínimo e o máximo do widget e até a borda da grade. */
export function resized(start: WidgetPlacement, dx: number, dy: number, grid: WidgetGrid, min: Size, max: Size): WidgetPlacement {
  const cells = cellsFromPixels(dx, dy, grid)
  return {
    ...start,
    w: clamp(start.w + cells.dx, min.w, Math.min(max.w, grid.columns - start.x)),
    h: clamp(start.h + cells.dy, min.h, Math.min(max.h, grid.rows - start.y)),
  }
}

/** Quantos quadros cabem em `length` com o lado perto do meio de `low`...`high` (como WidgetGrid.count). */
function countFor(length: number, low: number, high: number, gap: number): number {
  return clampCount(Math.round((length + gap) / ((low + high) / 2 + gap)), length, low, high, gap)
}

/** Como WidgetGrid.clamp: o lado do quadro fica entre `low` e `high`, se a faixa couber. */
function clampCount(count: number, length: number, low: number, high: number, gap: number): number {
  const fewest = Math.ceil((length + gap) / (high + gap))
  const most = Math.floor((length + gap) / (low + gap))
  if (fewest > most) return Math.max(1, count)
  return Math.max(1, Math.min(most, Math.max(fewest, count)))
}

/** Grade calculada como no app (WidgetGrid.swift), para a demonstração fora dele (`?widgets=demo`). */
/** `iconRows` null = altura toda. */
export function demoGrid(
  width: number,
  height: number,
  wantedRows?: number,
  iconColumns = 1,
  iconRows: number | null = 1,
  gap = 12,
  limits: [number, number] = [80, 112],
): WidgetGrid {
  const usableW = Math.max(0, width - 64)
  const usableH = Math.max(0, height - 56 - 32)
  const [low, high] = [Math.min(...limits), Math.max(...limits)]
  const rows = Math.max(1, wantedRows ?? countFor(usableH, low, high, gap))
  const cell = Math.max(0, (usableH - (rows - 1) * gap) / rows)
  let columns = cell > 0 ? Math.round((usableW + gap) / (cell + gap)) : 0
  if (wantedRows === undefined) columns = clampCount(columns, usableW, low, high, gap)
  columns = Math.max(cell > 0 && usableW > 0 ? 1 : 0, columns)
  const cellWidth = columns > 0 ? (usableW - (columns - 1) * gap) / columns : 0
  const ok = cell > 0 && cellWidth > 0
  const okRows = ok ? rows : 0
  const okColumns = ok ? columns : 0
  const reservedW = Math.min(Math.max(0, iconColumns), okColumns)
  const reservedH = Math.min(Math.max(1, iconRows ?? okRows), okRows)
  return {
    columns: okColumns,
    rows: okRows,
    cell,
    cellWidth: Math.max(0, cellWidth),
    gapX: gap,
    gapY: gap,
    originX: 32,
    originY: 56,
    reserved: reservedW > 0 && okRows > 0 ? { id: 'reserved', widget: 'reserved', x: okColumns - reservedW, y: 0, w: reservedW, h: reservedH } : undefined,
  }
}

/** Manda uma mensagem ao app; fora dele (navegador) não faz nada. */
export type AppMessage =
  | { type: 'layout'; items: WidgetPlacement[] }
  | { type: 'doneEditing' }
  | { type: 'openOptions'; id: string }
  | { type: 'removeWidget'; id: string }
  | { type: 'carry'; id: string; x: number; y: number; grabX: number; grabY: number }
  | { type: 'carryEnd'; drop: boolean }
  | { type: 'addWidget'; x?: number; y?: number }
  | { type: 'openShortcut'; id: string }
  | { type: 'open'; url: string }
  | { type: 'openApp'; id: string }

export function postToApp(message: AppMessage): boolean {
  const handler = window.webkit?.messageHandlers?.deskweb
  if (!handler) return false
  handler.postMessage(JSON.parse(JSON.stringify(message)))
  return true
}
