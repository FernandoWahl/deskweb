import { describe, expect, it } from 'vitest'
import { FIRST_METEOR, METEOR_GAP, makeMeteor, nextMeteorDelay } from './meteors'

const fixed = (...values: number[]) => {
  let i = 0
  return () => values[i++ % values.length]!
}

describe('estrelas cadentes', () => {
  it('a espera fica dentro dos limites', () => {
    expect(nextMeteorDelay(() => 0)).toBe(METEOR_GAP.min)
    expect(nextMeteorDelay(() => 0.999999)).toBeCloseTo(METEOR_GAP.max)
    expect(nextMeteorDelay(() => 0, true)).toBe(FIRST_METEOR.min)
  })

  it('desce em diagonal para a direita ou para a esquerda', () => {
    const right = makeMeteor(1440, 900, fixed(0.2, 0.5))
    const left = makeMeteor(1440, 900, fixed(0.8, 0.5))
    expect(right.angle).toBeGreaterThan(0)
    expect(right.angle).toBeLessThan(90)
    expect(left.angle).toBeGreaterThan(90)
    expect(left.angle).toBeLessThan(180)
  })

  it('o rastro inteiro fica dentro da tela e acima das montanhas', () => {
    for (const [w, h] of [[1440, 900], [3440, 1440], [1920, 1080]] as const)
    for (let i = 0; i < 500; i++) {
      const m = makeMeteor(w, h)
      const rad = (m.angle * Math.PI) / 180
      const endX = m.x + Math.cos(rad) * m.travel
      const endY = m.y + Math.sin(rad) * m.travel
      expect(m.x).toBeGreaterThanOrEqual(0)
      expect(endX).toBeGreaterThanOrEqual(0)
      expect(endX).toBeLessThanOrEqual(w)
      expect(endY).toBeLessThan(h - 340) // montanhas ocupam os últimos 340 px
      expect(m.duration).toBeGreaterThan(0.5)
    }
  })
})

describe('avião', () => {
  it('cruza a parte de cima do céu, devagar', async () => {
    const { makePlane, nextPlaneDelay, PLANE_GAP } = await import('./meteors')
    for (let i = 0; i < 200; i++) {
      const p = makePlane(900)
      expect(p.y).toBeGreaterThan(0)
      expect(p.y).toBeLessThan(900 - 340)
      expect(p.duration).toBeGreaterThanOrEqual(35)
    }
    expect(nextPlaneDelay(() => 0)).toBe(PLANE_GAP.min)
  })
})
