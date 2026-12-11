import { describe, expect, it } from 'vitest'
import { LAYER_POINTS } from './landscapes'
import { curveY, groundY, isNewYear, litByCpu, makeBurst, makeFlowers, makeTufts, momentsFor, parseSeason, seasonFor, walkFrames } from './life'

describe('estação', () => {
  it('inverte no hemisfério sul', () => {
    const july = new Date(2026, 6, 15)
    expect(seasonFor(july, 45)).toBe('summer')
    expect(seasonFor(july, -23.5)).toBe('winter')
    expect(seasonFor(new Date(2026, 3, 10), -23.5)).toBe('autumn')
    expect(seasonFor(new Date(2026, 11, 25), -23.5)).toBe('summer')
  })

  it('lê a estação da URL', () => {
    expect(parseSeason('autumn')).toBe('autumn')
    expect(parseSeason('verão')).toBeNull()
  })
})

describe('Réveillon', () => {
  it('só perto da meia-noite da virada', () => {
    expect(isNewYear(new Date(2026, 11, 31, 23, 55))).toBe(true)
    expect(isNewYear(new Date(2027, 0, 1, 0, 20))).toBe(true)
    expect(isNewYear(new Date(2026, 11, 31, 23, 40))).toBe(false)
    expect(isNewYear(new Date(2027, 0, 1, 1, 0))).toBe(false)
    expect(isNewYear(new Date(2026, 5, 1, 0, 10))).toBe(false)
  })
})

describe('momentos do dia', () => {
  it('amanhecer, entardecer e dia', () => {
    expect(momentsFor(-4, true)).toEqual({ day: false, dawn: true, dusk: false })
    expect(momentsFor(5, false)).toEqual({ day: true, dawn: false, dusk: true })
    expect(momentsFor(50, false)).toEqual({ day: true, dawn: false, dusk: false })
  })
})

describe('chão das camadas', () => {
  it('passa pelos pontos da curva', () => {
    for (const [x, y] of LAYER_POINTS.hills![2]!) expect(groundY('hills', 2, x)).toBeCloseTo(y, 1)
    expect(groundY('mountains', 0, 70)).toBeCloseTo(95) // entre (0,120) e (140,70), em linha reta
  })

  it('fica entre os pontos vizinhos numa curva suave', () => {
    const y = curveY([[0, 100], [100, 50], [200, 100]], 50)
    expect(y).toBeGreaterThan(50)
    expect(y).toBeLessThan(100)
  })

  it('sem curva conhecida, null', () => {
    expect(groundY('sea', 0, 100)).toBeNull()
  })

  it('quem anda segue o chão do começo ao fim', () => {
    const frames = walkFrames('dunes', 1, 600, 900, 10)
    expect(frames).toHaveLength(11)
    expect(frames[0]!.x).toBe(600)
    expect(frames[10]!.x).toBe(900)
    for (const f of frames) expect(f.y).toBeCloseTo(groundY('dunes', 1, f.x)!, 5)
  })
})

describe('campo', () => {
  it('capim cobre a largura, sempre igual', () => {
    const tufts = makeTufts()
    expect(tufts.length).toBeGreaterThan(40)
    expect(tufts[0]!.x).toBeLessThan(30)
    expect(tufts.at(-1)!.x).toBeGreaterThan(1400)
    expect(makeTufts()).toEqual(tufts)
  })

  it('mais flores na primavera que no inverno', () => {
    expect(makeFlowers('spring').length).toBeGreaterThan(makeFlowers('winter').length * 4)
    for (const f of makeFlowers('winter')) expect(f.color).toBe('#ffffff')
  })
})

describe('cidade e fogos', () => {
  it('mais CPU, mais janelas acesas', () => {
    const ranks = Array.from({ length: 200 }, (_, i) => i / 200)
    const lit = (cpu: number) => ranks.filter((r) => litByCpu(r, cpu)).length
    expect(lit(0)).toBe(30)
    expect(lit(100)).toBe(150)
    expect(lit(50)).toBeGreaterThan(lit(10))
    expect(lit(250)).toBe(lit(100))
  })

  it('fogos ficam no alto da tela', () => {
    for (let i = 0; i < 50; i++) {
      const b = makeBurst(i, 1440, 900)
      expect(b.x).toBeGreaterThan(0)
      expect(b.x).toBeLessThan(1440)
      expect(b.y).toBeLessThan(900 * 0.45)
      expect(b.sparks.length).toBeGreaterThanOrEqual(18)
    }
  })
})
