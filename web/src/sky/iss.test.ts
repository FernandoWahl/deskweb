import { describe, expect, it } from 'vitest'
import { demoIssLook, issBrightness, issLook, issVisible, makeSatrec } from './iss'

// TLE real de 18/12/2026 (Celestrak).
const TLE = {
  name: 'ISS (ZARYA)',
  line1: '1 25544U 98067A   26352.22342163  .00003658  00000+0  72265-4 0  9998',
  line2: '2 25544  51.6314 109.2370 0006957 140.9633 219.1859 15.49913420600286',
  fetched: '2026-12-18T12:00:00Z',
}
const SP = { lat: -23.55, lon: -46.63, city: 'São Paulo' }
const NOW = new Date('2026-12-18T22:00:00Z')

describe('ISS', () => {
  it('lê a órbita e recusa TLE velha ou quebrada', () => {
    expect(makeSatrec(TLE, NOW)).not.toBeNull()
    expect(makeSatrec(TLE, new Date('2027-01-10T00:00:00Z'))).toBeNull()
    expect(makeSatrec({ line1: 'x', line2: 'y' }, NOW)).toBeNull()
    expect(makeSatrec(null, NOW)).toBeNull()
  })

  it('fica entre 400 e 3000 km de quem olha quando está acima do horizonte', () => {
    const sat = makeSatrec(TLE, NOW)!
    let seen = 0
    for (let m = 0; m < 24 * 60; m += 1) {
      const look = issLook(sat, new Date(NOW.getTime() + m * 60_000), SP)!
      expect(look.azimuth).toBeGreaterThanOrEqual(0)
      expect(look.azimuth).toBeLessThan(360)
      if (look.altitude > 0) {
        seen++
        expect(look.rangeKm).toBeGreaterThan(380)
        expect(look.rangeKm).toBeLessThan(3000)
      }
    }
    // Algumas passagens por dia, de poucos minutos cada.
    expect(seen).toBeGreaterThan(5)
    expect(seen).toBeLessThan(120)
  })

  it('só aparece alta, iluminada e com o céu escuro', () => {
    const high = { altitude: 40, azimuth: 0, rangeKm: 600, sunlit: true }
    expect(issVisible(high, -8)).toBe(true)
    expect(issVisible(high, 5)).toBe(false)
    expect(issVisible({ ...high, sunlit: false }, -8)).toBe(false)
    expect(issVisible({ ...high, altitude: 4 }, -8)).toBe(false)
    expect(issBrightness(high)).toBeGreaterThan(issBrightness({ ...high, altitude: 12, rangeKm: 1800 }))
  })

  it('a passagem do Debug cruza o céu pelo norte', () => {
    const mid = demoIssLook(new Date(45_000))
    expect(mid.altitude).toBeGreaterThan(60)
    expect(mid.azimuth).toBeCloseTo(0, 0)
  })
})
