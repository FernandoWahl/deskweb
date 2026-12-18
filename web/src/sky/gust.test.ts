import { describe, expect, it } from 'vitest'
import { gustInterval, gustLean, gustLength, gustyWind } from './gust'

describe('rajadas de vento', () => {
  it('só há rajada quando o tempo diz vento forte', () => {
    expect(gustyWind({ wind: 0.2, strongWind: false })).toBe(false)
    // Vento moderado (rajadas de 26 a 40 km/h) não basta: o tempo não fala em vento.
    expect(gustyWind({ wind: 0.5, strongWind: false })).toBe(false)
    expect(gustyWind({ wind: 0.1, strongWind: true })).toBe(true)
  })

  it('mais vento, rajadas mais seguidas; com `often` vêm a cada 3 a 5 s', () => {
    const max = () => 0.999
    expect(gustInterval(1, false, false, max)).toBeLessThan(gustInterval(0.3, false, false, max))
    expect(gustInterval(0.5, false, false, () => 0)).toBe(8)
    expect(gustInterval(0.5, false, true, max)).toBeLessThan(5)
    expect(gustInterval(0.5, true, false, max)).toBeLessThan(7)
  })

  it('rajada dura de 2,5 a 7 s e inclina mais com mais vento', () => {
    expect(gustLength(0, () => 0)).toBe(2.5)
    expect(gustLength(1, () => 1)).toBe(7)
    expect(gustLean(1)).toBeGreaterThan(gustLean(0.3))
  })
})
