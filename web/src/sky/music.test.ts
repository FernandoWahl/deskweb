import { describe, expect, it } from 'vitest'
import { musicSpots } from './music'

const win = (blockX: number, y: number) => ({ x: blockX + 4, y, width: 4, blockX })

describe('musicSpots', () => {
  it('usa a janela mais alta de cada prédio', () => {
    expect(musicSpots([win(0, 50), win(0, 30), win(100, 40)], 5)).toEqual([
      { x: 6, y: 30 },
      { x: 106, y: 40 },
    ])
  })

  it('espalha os prédios escolhidos pela largura', () => {
    const windows = Array.from({ length: 10 }, (_, i) => win(i * 100, 60))
    expect(musicSpots(windows, 3).map((s) => s.x)).toEqual([106, 506, 806])
  })

  it('sem janelas ou sem pedido, nada', () => {
    expect(musicSpots([], 3)).toEqual([])
    expect(musicSpots([win(0, 1)], 0)).toEqual([])
  })
})
