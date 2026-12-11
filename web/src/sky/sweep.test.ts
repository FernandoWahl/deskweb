import { expect, it } from 'vitest'
import { computeSky } from './astro'

it('sol e lua andam sem saltos no arco (3 dias, de 2 em 2 min)', () => {
  const loc = { lat: -23.5505, lon: -46.6333, city: '' }
  const prev = { sun: null as number | null, moon: null as number | null }
  let jumps = 0
  for (let t = Date.UTC(2026, 11, 10, 0); t < Date.UTC(2026, 11, 13, 0); t += 2 * 60_000) {
    const sky = computeSky(new Date(t), loc)
    for (const key of ['sun', 'moon'] as const) {
      const value = key === 'sun' ? sky.sunArc : sky.moonArc
      const before = prev[key]
      if (value !== null && before !== null && Math.abs(value - before) > 0.02) jumps++
      if (value !== null && before === null && value > 0.02 && value < 0.98) jumps++
      prev[key] = value
    }
  }
  expect(jumps).toBe(0)
}, 60_000)
