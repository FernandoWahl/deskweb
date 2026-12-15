import { describe, expect, it } from 'vitest'
import { computeSky, phaseName, type SkyState } from './astro'
import { arcFor, moonShadowOffset } from './geometry'
import { sunPlacement } from './skypath'
import { PALETTES, blendFor, mixHex } from './scene'
import { contextNote, formatSpan, momentLabel, parseLocation } from './text'

const SP = { lat: -23.5505, lon: -46.6333, city: 'São Paulo' }
const ARC = arcFor(1440, 900)
const sunAt = (iso: string) => sunPlacement(computeSky(new Date(iso), SP), SP.lat, ARC).point
const utcMinutes = (d: Date | null) => (d ? d.getUTCHours() * 60 + d.getUTCMinutes() : -1)

describe('computeSky (São Paulo, 10/12/2026)', () => {
  it('meio-dia: sol alto, perto do centro e do topo', () => {
    const sky = computeSky(new Date('2026-12-10T15:00:00Z'), SP) // 12:00 local
    expect(sky.sunAltitude).toBeGreaterThan(75)
    const p = sunAt('2026-12-10T15:00:00Z')!
    expect(Math.abs(p.x - 720)).toBeLessThan(150)
    expect(p.y).toBeLessThan(200)
  })

  it('nascer ~05:15 e pôr ~18:45 (horário local, UTC-3)', () => {
    const sky = computeSky(new Date('2026-12-10T15:00:00Z'), SP)
    expect(Math.abs(utcMinutes(sky.sunrise) - (8 * 60 + 15))).toBeLessThan(20)
    expect(Math.abs(utcMinutes(sky.sunset) - (21 * 60 + 45))).toBeLessThan(20)
  })

  it('2 min antes do nascer: sol escondido ou na ponta esquerda, perto do horizonte', () => {
    const p = sunAt('2026-12-11T08:10:00Z') // 05:10 local
    expect(p === null || (p.x < 400 && p.y > 650)).toBe(true)
  })

  it('logo depois do pôr: sol escondido ou na ponta direita, perto do horizonte', () => {
    for (const minute of [47, 49]) {
      const p = sunAt(`2026-12-11T21:${minute}:00Z`) // 18:4x local
      expect(p === null || (p.x > 1040 && p.y > 650)).toBe(true)
    }
  })

  it('madrugada: sol abaixo do horizonte, sem posição no arco', () => {
    const sky = computeSky(new Date('2026-12-10T05:00:00Z'), SP) // 02:00 local
    expect(sky.sunAltitude).toBeLessThan(-10)
    expect(sunPlacement(sky, SP.lat, ARC).point).toBeNull()
    expect(sky.moonIllumination).toBeGreaterThanOrEqual(0)
    expect(sky.moonIllumination).toBeLessThanOrEqual(1)
  })
})

describe('fase da lua', () => {
  it('nomes', () => {
    expect(phaseName(0)).toBe('Nova')
    expect(phaseName(359)).toBe('Nova')
    expect(phaseName(45)).toBe('Crescente')
    expect(phaseName(90)).toBe('Quarto crescente')
    expect(phaseName(180)).toBe('Cheia')
    expect(phaseName(270)).toBe('Quarto minguante')
    expect(phaseName(315)).toBe('Minguante')
  })

  it('sombra: crescente no sul fica iluminada à esquerda', () => {
    expect(moonShadowOffset(64, 0.5, 90, -23)).toBe(32)
    expect(moonShadowOffset(64, 0.5, 90, 40)).toBe(-32)
    expect(moonShadowOffset(64, 0.5, 270, -23)).toBe(-32)
    expect(moonShadowOffset(64, 0, 0, -23)).toBe(0)
  })
})

describe('cena', () => {
  it('extremos usam as paletas do design', () => {
    expect(blendFor(-30, true).base).toBe(PALETTES.noite)
    expect(blendFor(60, true).base).toBe(PALETTES.dia)
    expect(blendFor(4, true)).toMatchObject({ base: PALETTES.aurora, weight: 0 })
    expect(blendFor(4, false)).toMatchObject({ base: PALETTES['por-do-sol'], weight: 0 })
  })

  it('mistura contínua', () => {
    const b = blendFor(-3, true)
    expect(b.base).toBe(PALETTES.noite)
    expect(b.top).toBe(PALETTES.aurora)
    expect(b.weight).toBeCloseTo(0.5)
    expect(mixHex('#000000', '#ffffff', 0.5)).toBe('#808080')
  })

  it('arco igual ao design em 1440×900', () => {
    const arc = arcFor(1440, 900)
    expect(arc).toEqual({ cx: 720, baseY: 700, radius: 600 })
  })
})

describe('textos', () => {
  const base: SkyState = {
    sunAltitude: 20, morning: false,
    moon: { altitude: -10, azimuth: 100, declination: 5 }, sun: { altitude: 20, azimuth: 250, declination: -23 },
    sunrise: new Date('2026-12-10T08:15:00Z'), sunset: new Date('2026-12-10T21:46:00Z'),
    solarNoon: new Date('2026-12-10T15:00:00Z'), moonPhaseAngle: 100, moonIllumination: 0.6,
    nextQuarter: { quarter: 2, date: new Date('2026-12-14T12:00:00Z') },
  }

  it('hora dourada', () => {
    expect(contextNote(base, new Date('2026-12-10T21:40:00Z'))).toBe('Hora dourada · pôr em 6 min')
  })
  it('sol a pino só com o sol alto de verdade', () => {
    expect(contextNote({ ...base, sunAltitude: 85 }, new Date('2026-12-10T15:00:00Z'))).toBe('Sol a pino · 6h46 até o pôr')
    expect(contextNote({ ...base, sunAltitude: 36 }, new Date('2026-12-10T15:00:00Z'))).toBe('6h46 até o pôr')
  })
  it('sol no horizonte antes do nascer: avisa que vai nascer', () => {
    const atHorizon = { ...base, sunAltitude: -0.8, morning: true }
    expect(contextNote(atHorizon, new Date('2026-12-10T08:13:00Z'))).toBe('Sol nasce em 2 min')
  })

  it('nasceu há pouco', () => {
    expect(contextNote(base, new Date('2026-12-10T08:33:00Z'))).toBe('Sol nasceu há 18 min')
  })
  it('noite: próxima fase', () => {
    const night = { ...base, sunAltitude: -30 }
    expect(contextNote(night, new Date('2026-12-10T01:30:00Z'))).toBe('Lua cheia em 4 dias')
    expect(momentLabel(night, new Date('2026-12-10T01:30:00Z'))).toBe('Noite')
  })
  it('duração', () => {
    expect(formatSpan(18 * 60_000)).toBe('18 min')
    expect(formatSpan(80 * 60_000)).toBe('1h20')
  })
  it('localização pela URL', () => {
    expect(parseLocation('?lat=-22.9&lon=-43.2&city=Rio')).toEqual({ lat: -22.9, lon: -43.2, city: 'Rio' })
    expect(parseLocation('')).toEqual(SP)
    expect(parseLocation('?lat=200&lon=0')).toEqual(SP)
  })
})
