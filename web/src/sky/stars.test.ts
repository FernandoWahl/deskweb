import { describe, expect, it } from 'vitest'
import { STAR_COLORS, makeStars } from './geometry'

describe('estrelas', () => {
  const stars = makeStars()

  it('posições iguais às do design (mesma semente)', () => {
    // Primeira estrela gerada pelo design com a semente 7.
    let seed = 7
    const rand = () => ((seed = (seed * 16807) % 2147483647), seed / 2147483647)
    expect(stars[0]!.x).toBeCloseTo(rand() * 100)
    expect(stars[0]!.y).toBeCloseTo(rand() * 62)
  })

  it('cores por temperatura: maioria branca, algumas azuladas e avermelhadas', () => {
    const count = (color: string) => stars.filter((s) => s.color === color).length
    const white = count('#f8f7ff') + count('#fff4ea') + count('#cad7ff')
    expect(white).toBeGreaterThan(stars.length / 2)
    expect(count('#aabfff')).toBeGreaterThan(0)
    expect(count('#ffbd6f') + count('#ffd2a1')).toBeGreaterThan(0)
    expect(STAR_COLORS.reduce((a, c) => a + c.weight, 0)).toBeCloseTo(1)
  })

  it('só algumas piscam, com ciclos diferentes', () => {
    const flickers = stars.filter((s) => s.flicker)
    expect(flickers.length).toBeGreaterThan(4)
    expect(flickers.length).toBeLessThan(30)
    expect(new Set(flickers.map((s) => s.flickerDuration.toFixed(1))).size).toBeGreaterThan(flickers.length / 2)
  })

  it('é sempre o mesmo céu', () => {
    expect(makeStars()).toEqual(stars)
  })
})
