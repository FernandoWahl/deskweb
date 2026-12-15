import { describe, expect, it } from 'vitest'
import { mistyDay, valleyMist, type MistMoment } from './mist'
import type { WeatherScene } from './weather'

const calm = { rain: 0, snow: 0, lightning: false, strongWind: false, wind: 0.05, fog: 0 } as WeatherScene
const at = (sunAltitude: number, extra: Partial<MistMoment> = {}): MistMoment => ({
  sunAltitude,
  morning: true,
  date: new Date(2026, 10, 3),
  season: 'autumn',
  rainRecently: true,
  ...extra,
})

describe('neblina no vale', () => {
  it('cheia de madrugada e no nascer do sol, some até o sol passar de 14°', () => {
    expect(valleyMist(calm, at(-3))).toBeGreaterThan(0.8)
    expect(valleyMist(calm, at(8))).toBeLessThan(valleyMist(calm, at(2)))
    expect(valleyMist(calm, at(15))).toBe(0)
    expect(valleyMist(calm, at(-8))).toBe(0)
  })

  it('só de manhã, sem chuva, neve, raio nem vento forte', () => {
    expect(valleyMist(calm, at(2, { morning: false }))).toBe(0)
    expect(valleyMist({ ...calm, rain: 0.4 }, at(2))).toBe(0)
    expect(valleyMist({ ...calm, strongWind: true }, at(2))).toBe(0)
    expect(valleyMist({ ...calm, wind: 0.5 }, at(2))).toBe(0)
  })

  it('sem chuva recente, depende do dia (fixo durante a manhã)', () => {
    const day = new Date(2026, 4, 10)
    const a = valleyMist(calm, at(2, { rainRecently: false, date: day, season: 'spring' }))
    const b = valleyMist(calm, at(5, { rainRecently: false, date: new Date(2026, 4, 10, 8), season: 'spring' }))
    expect(a > 0).toBe(b > 0)
    expect(valleyMist(calm, at(2, { rainRecently: false, date: day, season: 'spring' }), true)).toBeGreaterThan(0)
  })

  it('no outono há mais manhãs com neblina que no verão', () => {
    const days = Array.from({ length: 365 }, (_, i) => new Date(2026, 0, 1 + i))
    const autumn = days.filter((d) => mistyDay(d, 'autumn')).length
    const summer = days.filter((d) => mistyDay(d, 'summer')).length
    expect(autumn).toBeGreaterThan(summer)
  })
})
