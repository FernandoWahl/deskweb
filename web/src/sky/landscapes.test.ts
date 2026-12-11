import { describe, expect, it } from 'vitest'
import {
  LANDSCAPES,
  LAKE_SHORE,
  SEA_HORIZON,
  makeCity,
  makeFireflies,
  parseLandscape,
  silhouettes,
  smoothLine,
  waveBand,
} from './landscapes'

/** Menor y (ponto mais alto) que aparece num caminho SVG. */
function numbers(d: string) {
  return [...d.matchAll(/-?\d+(?:\.\d+)?/g)].map((m) => Number(m[0]))
}

describe('paisagens', () => {
  it('lê o nome vindo da URL ou dos ajustes', () => {
    expect(parseLandscape('sea')).toBe('sea')
    expect(parseLandscape('vulcão')).toBeNull()
    expect(parseLandscape(undefined)).toBeNull()
  })

  it('toda silhueta tem três camadas fechadas e números válidos', () => {
    for (const id of LANDSCAPES) {
      const layers = silhouettes(id)
      if (!layers) continue
      expect(layers).toHaveLength(3)
      for (const d of layers) {
        expect(d.endsWith('Z')).toBe(true)
        expect(numbers(d).every(Number.isFinite)).toBe(true)
      }
    }
    expect(silhouettes('sea')).toBeNull()
    expect(silhouettes('lake')).toBeNull()
  })

  it('a camada da frente cobre a faixa de informações (≥ 140 px de baixo)', () => {
    for (const id of LANDSCAPES) {
      const front = silhouettes(id)?.[2]
      if (!front) continue
      // Toda base visível da frente fica a no máximo y = 200 (340 − 140); os picos podem subir mais.
      const ys = numbers(front).filter((_, i) => i % 2 === 1)
      expect(Math.max(...ys.filter((y) => y < 340))).toBeLessThanOrEqual(207)
    }
    expect(SEA_HORIZON).toBeLessThan(200)
    expect(LAKE_SHORE).toBeLessThanOrEqual(200)
  })

  it('curva suave começa e termina nos pontos dados', () => {
    const d = smoothLine([[0, 10], [50, 0], [100, 10]])
    expect(d.startsWith('M0 10')).toBe(true)
    expect(d.endsWith('100 10')).toBe(true)
  })

  it('onda se repete a cada 1440 (desliza sem emenda)', () => {
    const d = waveBand(200, 5, 240)
    expect(d).toContain(' 1440 200')
    expect(d).toContain(' 2880 200')
  })

  it('cidade: janelas dentro dos prédios do meio, algumas acesas e algumas piscando', () => {
    const { windows } = makeCity()
    expect(windows.length).toBeGreaterThan(50)
    expect(windows.length).toBeLessThan(1500)
    expect(windows.some((w) => w.lit)).toBe(true)
    expect(windows.some((w) => !w.lit)).toBe(true)
    expect(windows.some((w) => w.period > 0)).toBe(true)
    expect(makeCity().windows).toEqual(windows) // mesma cidade a cada carregamento
  })

  it('vagalumes ficam perto do chão', () => {
    for (const f of makeFireflies()) {
      expect(f.bottom).toBeLessThan(175) // o campo sobe ~150 px; voam rente a ele
      expect(f.left).toBeGreaterThanOrEqual(0)
      expect(f.left).toBeLessThanOrEqual(100)
    }
  })
})
