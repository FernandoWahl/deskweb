import { describe, expect, it } from 'vitest'
import type { WidgetPlacement } from '../deskweb/types'
import { demoGrid, fits, moved, rectOf, resized } from './layout'

// Mesmo caso do teste em Swift: 1440 × 900 com 6 linhas → 10 × 6 quadros de 125,33, reserva de 2.
const grid = demoGrid(1440, 900, 6, 1, 2)
const item = (id: string, x: number, y: number, w: number, h: number): WidgetPlacement => ({ id, widget: 'clock', x, y, w, h })

describe('grade', () => {
  it('bate com o app e encaixa quadrados na tela', () => {
    expect(grid).toMatchObject({ columns: 10, rows: 6, originX: 32, originY: 56, gapX: 12, gapY: 12 })
    expect(grid.cell).toBeCloseTo((812 - 60) / 6)
    expect(grid.cellWidth).toBeCloseTo((1376 - 108) / 10)
    expect(grid.rows * grid.cell + (grid.rows - 1) * grid.gapY).toBeCloseTo(812)
    expect(grid.columns * grid.cellWidth! + (grid.columns - 1) * grid.gapX).toBeCloseTo(1376)
    const auto = demoGrid(1440, 900)
    expect(auto).toMatchObject({ rows: 8, columns: 13 })
    expect(auto.cellWidth).toBeCloseTo((1376 - 144) / 13)
    expect(grid.reserved).toMatchObject({ x: 9, y: 0, w: 1, h: 2 })
    expect(demoGrid(1440, 900, 6).reserved?.h).toBe(1)
    expect(demoGrid(1440, 900, 6, 0).reserved).toBeUndefined()
    expect(demoGrid(1440, 900, 6, 3, null).reserved).toMatchObject({ x: 7, y: 0, w: 3, h: 6 })
    expect(demoGrid(1440, 900, 6, 99, 99).reserved).toMatchObject({ x: 0, w: 10, h: 6 })
    const big = demoGrid(2560, 1440)
    expect(big.columns).toBeGreaterThan(10)
    expect(big.rows).toBeGreaterThan(6)
  })

  it('valida limites, sobreposição e área reservada', () => {
    const a = item('a', 0, 0, 2, 2)
    expect(fits(a, [a], grid)).toBe(true)
    expect(fits(item('b', 1, 1, 2, 1), [a], grid)).toBe(false)
    expect(fits(item('b', 8, 0, 2, 1), [], grid)).toBe(false)
    expect(fits(item('b', 9, 2, 1, 1), [], grid)).toBe(true)
    expect(fits(item('b', 0, 5, 1, 2), [], grid)).toBe(false)
  })

  it('converte quadros em px', () => {
    const r = rectOf(item('a', 1, 2, 2, 1), grid)
    expect(r.left).toBeCloseTo(grid.originX + grid.cellWidth! + grid.gapX)
    expect(r.top).toBeCloseTo(56 + 2 * (grid.cell + 12))
    expect(r.width).toBeCloseTo(2 * grid.cellWidth! + grid.gapX)
    expect(r.height).toBeCloseTo(grid.cell)
  })

  it('arrasta em quadros sem sair da grade', () => {
    const a = item('a', 2, 2, 2, 1)
    expect(moved(a, grid.cell + grid.gapX, -10, grid)).toMatchObject({ x: 3, y: 2 })
    expect(moved(a, 60, 80, grid)).toMatchObject({ x: 2, y: 3 })
    expect(moved(a, -9999, 9999, grid)).toMatchObject({ x: 0, y: 5 })
    expect(moved(a, 9999, 0, grid)).toMatchObject({ x: 8 })
  })

  it('redimensiona entre o mínimo, o máximo e a borda', () => {
    const a = item('a', 7, 4, 2, 1)
    const min = { w: 2, h: 1 }
    const max = { w: 6, h: 3 }
    expect(resized(a, grid.cell + grid.gapX, grid.cell + 12, grid, min, max)).toMatchObject({ w: 3, h: 2 })
    expect(resized(a, 9999, 9999, grid, min, max)).toMatchObject({ w: 3, h: 2 }) // borda: 10 - 7 e 6 - 4
    expect(resized(a, -9999, -9999, grid, min, max)).toMatchObject({ w: 2, h: 1 })
  })
})
