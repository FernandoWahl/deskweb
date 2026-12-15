import { describe, expect, it } from 'vitest'
import { computeSky } from './astro'
import { arcFor } from './geometry'
import { brightLimbAngle, culminatesSouth, lowMoon, moonPlacement, skyPoint } from './skypath'

const arc = arcFor(1440, 900) // centro 720, horizonte em y = 700, raio 600
const POA = { lat: -30.03, lon: -51.23, city: '' }
const QUITO = { lat: -0.18, lon: -78.47, city: '' }
const OSLO = { lat: 59.91, lon: 10.75, city: '' }
const TROMSO = { lat: 69.65, lon: 18.96, city: '' }

describe('projeção no arco', () => {
  it('a pino fica no topo, ao centro', () => {
    const p = skyPoint({ altitude: 90, azimuth: 0, declination: 0 }, 0, arc)
    expect(p.x).toBeCloseTo(720)
    expect(p.y).toBeCloseTo(100)
    expect(p.visible).toBeCloseTo(1)
  })

  it('leste no horizonte na ponta esquerda e oeste na direita, nos dois hemisférios', () => {
    for (const lat of [-30, 45]) {
      const east = skyPoint({ altitude: 0, azimuth: 90, declination: 0 }, lat, arc)
      const west = skyPoint({ altitude: 0, azimuth: 270, declination: 0 }, lat, arc)
      expect(east.x).toBeCloseTo(120)
      expect(west.x).toBeCloseTo(1320)
      expect(east.y).toBeCloseTo(700)
    }
  })

  it('a cena olha para o lado em que o astro culmina', () => {
    expect(culminatesSouth(-23, -0.2)).toBe(true) // sol de dezembro em Quito
    expect(culminatesSouth(10, -30)).toBe(false) // Porto Alegre
    expect(culminatesSouth(20, 60)).toBe(true) // Oslo
  })

  it('o astro que nasce "atrás" de quem olha (sol de verão) já aparece no nascer', () => {
    const p = skyPoint({ altitude: 1, azimuth: 117, declination: -23 }, -30, arc)
    expect(p.visible).toBe(1)
    expect(p.x).toBeGreaterThan(0)
  })

  it('baixo atrás de quem olha fica escondido; abaixo do horizonte também', () => {
    expect(skyPoint({ altitude: 5, azimuth: 0, declination: 25 }, 69.65, arc).visible).toBe(0)
    expect(skyPoint({ altitude: -2, azimuth: 180, declination: 0 }, 45, arc).visible).toBe(0)
  })

  it('esmaece sem pulo ao passar para trás', () => {
    let before = 1
    for (let az = 140; az <= 175; az += 0.5) {
      const v = skyPoint({ altitude: 3, azimuth: 180 + az, declination: 0 }, 45, arc).visible
      expect(before - v).toBeLessThan(0.15)
      before = v
    }
    expect(before).toBe(0)
  })
})

describe('lua no céu real', () => {
  it('Porto Alegre: a cheia de junho passa quase a pino, a de dezembro baixa', () => {
    const june = computeSky(new Date('2026-06-30T03:37Z'), POA)
    const dec = computeSky(new Date('2026-12-24T03:00Z'), POA)
    expect(june.moon.altitude).toBeGreaterThan(80)
    expect(dec.moon.altitude).toBeLessThan(40)
    expect(moonPlacement(june, POA.lat, arc).point!.y).toBeLessThan(moonPlacement(dec, POA.lat, arc).point!.y - 200)
  })

  it('Tromsø: dias sem a lua nascer e dias sem ela se pôr no mesmo mês', () => {
    const minMax = (day: number) => {
      let lo = 90
      let hi = -90
      for (let h = 0; h < 24; h += 0.5) {
        const a = computeSky(new Date(Date.UTC(2026, 11, day) + h * 3_600_000), TROMSO).moon.altitude
        lo = Math.min(lo, a)
        hi = Math.max(hi, a)
      }
      return { lo, hi }
    }
    expect(minMax(9).hi).toBeLessThan(0)
    expect(minMax(23).lo).toBeGreaterThan(0)
  })

  it('Tromsø: a lua circumpolar some atrás de quem olha quando passa baixa pelo norte', () => {
    const noon = computeSky(new Date('2026-12-23T12:00Z'), TROMSO)
    const night = computeSky(new Date('2026-12-23T00:00Z'), TROMSO)
    expect(noon.moon.altitude).toBeGreaterThan(0)
    expect(moonPlacement(noon, TROMSO.lat, arc).visible).toBeLessThan(0.5)
    expect(moonPlacement(night, TROMSO.lat, arc).visible).toBe(1)
  })

  it('a crescente do entardecer deita perto do Equador, fica em pé em Oslo e vira "C" no Brasil', () => {
    const tilt = (iso: string, loc: typeof POA) => moonPlacement(computeSky(new Date(iso), loc), loc.lat, arc).tilt!
    expect(Math.abs(tilt('2026-12-12T23:45Z', QUITO) - 90)).toBeLessThan(15) // luz de baixo
    expect(Math.abs(tilt('2026-12-12T15:30Z', OSLO))).toBeLessThan(35) // luz da direita ("D")
    expect(tilt('2026-12-12T23:15Z', POA)).toBeGreaterThan(100) // luz da esquerda, por baixo ("C")
  })

  it('a luz aponta para o sol', () => {
    // Olhando a lua ao sul, o sol a sudeste fica à esquerda: luz da esquerda (±180°).
    expect(Math.abs(brightLimbAngle({ altitude: 30, azimuth: 180 }, { altitude: 30, azimuth: 120 }))).toBeGreaterThan(150)
    // Sol logo abaixo da lua: luz de baixo (90°).
    expect(brightLimbAngle({ altitude: 30, azimuth: 180 }, { altitude: 5, azimuth: 180 })).toBeCloseTo(90)
  })

  it('lua baixa: maior e alaranjada só perto do horizonte', () => {
    expect(lowMoon(30)).toEqual({ scale: 1, warm: 0 })
    expect(lowMoon(0).scale).toBeCloseTo(1.12)
    expect(lowMoon(5).warm).toBeCloseTo(0.5)
  })

  it('fase forçada no debug com a lua abaixo do horizonte: ponto fixo, sem inclinação', () => {
    const sky = computeSky(new Date('2026-12-09T12:00Z'), TROMSO)
    expect(moonPlacement(sky, TROMSO.lat, arc).point).toBeNull()
    const forced = moonPlacement(sky, TROMSO.lat, arc, true)
    expect(forced.point).not.toBeNull()
    expect(forced.tilt).toBeNull()
  })
})
