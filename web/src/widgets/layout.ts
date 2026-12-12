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

/** Retângulo em px de um widget (ou de um quadro, com w = h = 1). */
export function rectOf(item: Pick<WidgetPlacement, 'x' | 'y' | 'w' | 'h'>, grid: WidgetGrid) {
  const { cell, gapX, gapY } = grid
  return {
    left: grid.originX + item.x * (cell + gapX),
    top: grid.originY + item.y * (cell + gapY),
    width: item.w * cell + (item.w - 1) * gapX,
    height: item.h * cell + (item.h - 1) * gapY,
  }
}

/** Deslocamento em px → deslocamento em quadros (arredonda para o quadro mais próximo). */
export function cellsFromPixels(dx: number, dy: number, grid: WidgetGrid): { dx: number; dy: number } {
  return { dx: Math.round(dx / (grid.cell + grid.gapX)), dy: Math.round(dy / (grid.cell + grid.gapY)) }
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

/** Grade calculada como no app (WidgetGrid.swift), para a demonstração fora dele (`?widgets=demo`). */
/** `iconRows` null = altura toda. */
export function demoGrid(width: number, height: number, wantedRows?: number, iconColumns = 1, iconRows: number | null = 1, gap = 12): WidgetGrid {
  const usableW = Math.max(0, width - 64)
  const usableH = Math.max(0, height - 56 - 32)
  const rows = Math.max(1, wantedRows ?? Math.round((usableH + gap) / (120 + gap)))
  const cell = Math.max(0, (usableH - (rows - 1) * gap) / rows)
  const columns = cell > 0 ? Math.max(0, Math.floor((usableW + gap) / (cell + gap))) : 0
  const ok = cell > 0 && columns > 0
  const okRows = ok ? rows : 0
  const okColumns = ok ? columns : 0
  const reservedW = Math.min(Math.max(0, iconColumns), okColumns)
  const reservedH = Math.min(Math.max(1, iconRows ?? okRows), okRows)
  return {
    columns: ok ? columns : 0,
    rows: ok ? rows : 0,
    cell,
    gapX: columns > 1 ? (usableW - columns * cell) / (columns - 1) : gap,
    gapY: gap,
    originX: 32 + (columns === 1 ? (usableW - cell) / 2 : 0),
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
  | { type: 'addWidget'; x?: number; y?: number }

export function postToApp(message: AppMessage): boolean {
  const handler = window.webkit?.messageHandlers?.deskweb
  if (!handler) return false
  handler.postMessage(JSON.parse(JSON.stringify(message)))
  return true
}
