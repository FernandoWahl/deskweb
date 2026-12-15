import { describe, expect, it } from 'vitest'
import { analemmaPositions, computeSky, sunDayPath, sunPositionAt } from './astro'
import { arcFor } from './geometry'
import { brightLimbAngle, culminatesSouth, forcedMoonTime, lowMoon, moonPlacement, skyPoint, sunPlacement, tracePath } from './skypath'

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

  it('a crescente do entardecer deita perto do Equador, fica em pé em Oslo e, no Brasil (cena espelhada), acende para o sol à direita', () => {
    const tilt = (iso: string, loc: typeof POA) => moonPlacement(computeSky(new Date(iso), loc), loc.lat, arc).tilt!
    expect(Math.abs(tilt('2026-12-12T23:45Z', QUITO) - 90)).toBeLessThan(15) // luz de baixo
    expect(Math.abs(tilt('2026-12-12T15:30Z', OSLO))).toBeLessThan(35) // luz da direita ("D")
    const poa = tilt('2026-12-12T23:15Z', POA)
    expect(poa).toBeGreaterThan(0) // luz da direita, por baixo: o sol se pôs à direita da tela
    expect(poa).toBeLessThan(90)
  })

  it('na cena, a luz da lua aponta para o sol desenhado (São Paulo, 15/12, 16h30)', () => {
    const SP = { lat: -23.55, lon: -46.63, city: '' }
    const sky = computeSky(new Date('2026-12-15T19:30Z'), SP)
    const moon = moonPlacement(sky, SP.lat, arc)
    const sun = sunPlacement(sky, SP.lat, arc).point!
    const toSun = (Math.atan2(sun.y - moon.point!.y, sun.x - moon.point!.x) * 180) / Math.PI
    expect(Math.abs(moon.tilt! - toSun)).toBeLessThan(1)
    expect(sun.x).toBeGreaterThan(moon.point!.x) // o sol da tarde está à direita
  })

  it('a luz aponta para o sol (direção real, sem espelho)', () => {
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

  it('fase forçada no debug: a lua anda com a hora, atrasada em relação ao sol pela fase', () => {
    const now = new Date('2026-12-14T23:00Z') // 18:00 em Quito, sol a oeste
    // Quarto crescente (90°): ~6h12 de atraso, ou seja, onde o sol estava perto do meio-dia: alto no céu.
    const half = forcedMoonTime(now, 90)
    expect((now.getTime() - half.getTime()) / 3_600_000).toBeCloseTo(6.21, 1)
    const moon = sunPositionAt(half, QUITO)
    expect(moon.altitude).toBeGreaterThan(60)
    // A luz da lua aponta para o sol (que está a oeste, à direita na cena espelhada... e à direita da lua real).
    const sky = computeSky(now, QUITO)
    const place = moonPlacement({ ...sky, moon }, QUITO.lat, arc)
    expect(place.point).not.toBeNull()
    expect(place.tilt).not.toBeNull()
    // Lua nova (0°) fica junto do sol; cheia (180°) do lado oposto, abaixo do horizonte nesse horário.
    expect(sunPositionAt(forcedMoonTime(now, 180), QUITO).altitude).toBeLessThan(0)
  })
})

describe('sol no céu real', () => {
  const noonAlt = (iso: string) => {
    // Maior altura do dia (meio-dia solar), de 5 em 5 minutos.
    const day = new Date(iso).getTime()
    let best = -90
    for (let m = 0; m < 24 * 60; m += 5) best = Math.max(best, computeSky(new Date(day + m * 60_000), POA).sunAltitude)
    return best
  }

  it('Porto Alegre: ~36° ao meio-dia em junho e ~83° em dezembro', () => {
    expect(Math.abs(noonAlt('2026-06-21T00:00Z') - 36.5)).toBeLessThan(1)
    expect(Math.abs(noonAlt('2026-12-21T00:00Z') - 83.4)).toBeLessThan(1)
  })

  it('Tromsø no sol da meia-noite: visível ao meio-dia, acima do horizonte mas escondido à meia-noite', () => {
    const noon = computeSky(new Date('2026-06-21T11:00Z'), TROMSO)
    const midnight = computeSky(new Date('2026-06-20T23:00Z'), TROMSO)
    expect(sunPlacement(noon, TROMSO.lat, arc).visible).toBe(1)
    expect(midnight.sunAltitude).toBeGreaterThan(0)
    expect(sunPlacement(midnight, TROMSO.lat, arc).point).toBeNull()
  })

  it('Tromsø na noite polar: o sol não aparece nem ao meio-dia (e o céu fica no crepúsculo)', () => {
    const noon = computeSky(new Date('2026-12-21T11:00Z'), TROMSO)
    expect(noon.sunAltitude).toBeLessThan(0)
    expect(noon.sunAltitude).toBeGreaterThan(-6)
    expect(sunPlacement(noon, TROMSO.lat, arc).point).toBeNull()
  })

  it('Quito: o sol do meio-dia de dezembro aparece (passa ao sul, com a cena virada para ele)', () => {
    const p = sunPlacement(computeSky(new Date('2026-12-21T17:10Z'), QUITO), QUITO.lat, arc)
    expect(p.visible).toBe(1)
    expect(p.point!.y).toBeLessThan(300)
  })

  it('analema: na mesma hora do relógio, o sol desenha um 8 (o vaivém horizontal troca de sentido 4 vezes)', () => {
    const xs = analemmaPositions(new Date(2026, 0, 1, 12, 0), POA).map((pos) => skyPoint(pos, POA.lat, arc).x)
    let turns = 0
    for (let i = 2; i < xs.length; i++) {
      if (Math.sign(xs[i]! - xs[i - 1]!) !== Math.sign(xs[i - 1]! - xs[i - 2]!)) turns++
    }
    expect(turns).toBe(4)
  })

  it('caminho do dia: um traço contínuo de dia e nada na noite polar', () => {
    expect(tracePath(sunDayPath(new Date('2026-12-21T12:00Z'), POA), POA.lat, arc)).toMatch(/^M[^M]+$/)
    expect(tracePath(sunDayPath(new Date('2026-12-21T12:00Z'), TROMSO), TROMSO.lat, arc)).toBe('')
  })
})

it('sem saltos no ano todo (Porto Alegre e Tromsø, de 20 em 20 min)', () => {
  for (const loc of [POA, TROMSO]) {
    let before: { x: number; y: number } | null = null
    for (let t = Date.UTC(2026, 0, 1); t < Date.UTC(2027, 0, 1); t += 20 * 60_000) {
      const p = sunPlacement(computeSky(new Date(t), loc), loc.lat, arc).point
      if (p && before) expect(Math.hypot(p.x - before.x, p.y - before.y)).toBeLessThan(80)
      before = p
    }
  }
}, 120_000)
