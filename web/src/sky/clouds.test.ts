import { describe, expect, it } from 'vitest'
import { cumulus, makeClouds, puffsPath, stratus } from './clouds'
import { seeded } from './geometry'

describe('nuvens vetoriais', () => {
  it('o mesmo sorteio dá o mesmo céu (o desenho não muda entre renders)', () => {
    expect(makeClouds(seeded(5), 6)).toEqual(makeClouds(seeded(5), 6))
  })

  it('a caixa termina na base reta (y = 0) e cobre todos os gomos', () => {
    for (const shape of [cumulus(seeded(1), 260, 90), stratus(seeded(2), 300, 40)]) {
      const { box, puffs } = shape
      expect(box.y + box.height).toBeCloseTo(0, 0)
      for (const p of puffs) {
        expect(p.cx - p.r).toBeGreaterThanOrEqual(box.x)
        expect(p.cx + p.r).toBeLessThanOrEqual(box.x + box.width)
        expect(p.cy - p.r).toBeGreaterThanOrEqual(box.y)
      }
    }
  })

  it('o cúmulo não passa da altura pedida', () => {
    const { puffs } = cumulus(seeded(9), 300, 100)
    expect(Math.min(...puffs.map((p) => p.cy - p.r))).toBeGreaterThanOrEqual(-100.5)
  })

  it('as de perto ficam mais altas na tela e andam mais rápido que as de longe', () => {
    const sky = makeClouds(seeded(2207), 10)
    const far = sky.filter((c) => c.depth < 0.35)
    const near = sky.filter((c) => c.depth > 0.75)
    expect(far.length).toBeGreaterThan(0)
    expect(near.length).toBeGreaterThan(0)
    expect(Math.max(...near.map((c) => c.speed))).toBeGreaterThan(Math.max(...far.map((c) => c.speed)))
    expect(Math.min(...far.map((c) => c.top))).toBeGreaterThan(Math.max(...near.map((c) => c.top)) - 10)
  })

  it('gera um círculo fechado por gomo no path', () => {
    const d = puffsPath([{ cx: 10, cy: -5, r: 5 }], 0, -2)
    expect(d).toBe('M5 -7a5 5 0 1 0 10 0a5 5 0 1 0 -10 0Z')
  })
})
