import { describe, expect, it } from 'vitest'
import {
  eclipseDarkness,
  eclipsedSunAltitude,
  isSupermoon,
  lunarEclipseAt,
  moonDistanceKm,
  moonScale,
  overlapFraction,
  solarEclipseAt,
} from './eclipses'
import { daysFromPeak, SHOWERS, showerAt, showerRate } from './showers'

const SP = { lat: -23.55, lon: -46.63, city: 'São Paulo' }
const BURGOS = { lat: 42.34, lon: -3.7, city: 'Burgos' }

describe('área coberta entre dois discos', () => {
  it('vai de 0 (separados) a 1 (cobre tudo) e é parcial no meio', () => {
    expect(overlapFraction(1, 1, 2.5)).toBe(0)
    expect(overlapFraction(1, 1.05, 0)).toBe(1)
    expect(overlapFraction(1, 0.9, 0)).toBeCloseTo(0.81, 5) // anular: sobra o anel
    const half = overlapFraction(1, 1, 0.81)
    expect(half).toBeGreaterThan(0.4)
    expect(half).toBeLessThan(0.6)
  })
})

describe('eclipse solar', () => {
  it('em São Paulo, 06/02/2027 às 13h21 (UTC−3), cobre cerca de 3/4 do sol', () => {
    const e = solarEclipseAt(new Date('2027-02-06T16:21:00Z'), SP)
    expect(e).not.toBeNull()
    expect(e!.coverage).toBeGreaterThan(0.6)
    expect(e!.coverage).toBeLessThan(0.9)
  })

  it('é total na Espanha em 12/08/2026 (lua maior que o sol)', () => {
    let best = 0
    let radius = 0
    for (let m = 0; m <= 30; m++) {
      const e = solarEclipseAt(new Date(Date.UTC(2026, 7, 12, 18, 15 + m)), BURGOS)
      if (e && e.coverage > best) ({ coverage: best, moonRadius: radius } = e)
    }
    expect(best).toBeGreaterThan(0.995)
    expect(radius).toBeGreaterThan(1)
  })

  it('fora de eclipse não há nada', () => {
    expect(solarEclipseAt(new Date('2027-02-20T16:00:00Z'), SP)).toBeNull()
  })

  it('escurece pouco num parcial e vira noite na totalidade', () => {
    expect(eclipseDarkness(0.3)).toBe(0)
    expect(eclipseDarkness(0.78)).toBeGreaterThan(0.1)
    expect(eclipseDarkness(0.78)).toBeLessThan(0.5)
    expect(eclipseDarkness(1)).toBe(1)
    expect(eclipsedSunAltitude(50, 1)).toBeLessThan(-12)
    expect(eclipsedSunAltitude(50, 0)).toBe(50)
  })
})

describe('eclipse lunar', () => {
  it('lua vermelha no meio do eclipse total de 03/03/2026 e normal um dia depois', () => {
    const total = lunarEclipseAt(new Date('2026-03-03T11:33:00Z'))
    expect(total?.kind).toBe('total')
    expect(total?.red).toBe(1)
    expect(lunarEclipseAt(new Date('2026-03-04T11:33:00Z'))).toBeNull()
  })

  it('na fase parcial fica avermelhada só em parte', () => {
    // Totalidade dura ~1 h; 1h20 antes do máximo ainda está na parcial.
    const partial = lunarEclipseAt(new Date('2026-03-03T10:13:00Z'))
    expect(partial?.kind).toBe('total')
    expect(partial!.red).toBeGreaterThan(0)
    expect(partial!.red).toBeLessThan(1)
  })
})

describe('superlua', () => {
  it('o disco cresce perto do perigeu e encolhe no apogeu', () => {
    expect(moonScale(357_000)).toBeGreaterThan(1.07)
    expect(moonScale(406_000)).toBeLessThan(0.95)
    const d = moonDistanceKm(new Date('2026-12-24T01:28:00Z'))
    expect(d).toBeGreaterThan(350_000)
    expect(d).toBeLessThan(410_000)
    expect(isSupermoon(1, 357_000)).toBe(true)
    expect(isSupermoon(0.5, 357_000)).toBe(false)
    expect(isSupermoon(1, 390_000)).toBe(false)
  })
})

describe('chuvas de meteoros', () => {
  it('Perseidas no pico em 12 de agosto, nada no meio de junho', () => {
    const p = showerAt(new Date(2026, 7, 12, 23))
    expect(p?.shower.id).toBe('perseids')
    expect(p!.level).toBeGreaterThan(0.9)
    expect(p!.peak).toBe(true)
    expect(showerAt(new Date(2026, 5, 15, 23))).toBeNull()
  })

  it('conta os dias do pico na virada do ano (Quadrântidas)', () => {
    const q = SHOWERS.find((s) => s.id === 'quadrantids')!
    expect(daysFromPeak(q, new Date(2026, 11, 30, 12))).toBeCloseTo(-4, 5)
    expect(showerAt(new Date(2026, 11, 14, 23))?.shower.id).toBe('geminids')
  })

  it('mais meteoros com o radiante alto; nenhum a mais com ele abaixo do horizonte', () => {
    const p = showerAt(new Date(2026, 7, 12, 23))
    expect(showerRate(p, -5)).toBe(1)
    expect(showerRate(p, 60)).toBeGreaterThan(showerRate(p, 15))
    expect(showerRate(p, 90)).toBeLessThanOrEqual(6)
  })
})
