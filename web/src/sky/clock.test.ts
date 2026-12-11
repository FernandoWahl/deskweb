import { describe, expect, it } from 'vitest'
import { createClock, isSimulated, parseSimulation } from './clock'

describe('simulação', () => {
  it('sem parâmetros: hora real', () => {
    const sim = parseSimulation('')
    expect(sim).toEqual({ start: null, speed: 1 })
    expect(isSimulated(sim)).toBe(false)
    expect(createClock(sim, () => 1000)().getTime()).toBe(1000)
  })

  it('at sozinho congela', () => {
    const sim = parseSimulation('?at=2026-12-25T21:30')
    expect(sim.speed).toBe(0)
    expect(sim.start).toEqual(new Date(2026, 11, 25, 21, 30))
    let real = 0
    const clock = createClock(sim, () => real)
    real = 60_000
    expect(clock()).toEqual(new Date(2026, 11, 25, 21, 30))
  })

  it('at + speed anda acelerado', () => {
    let real = 5_000
    const clock = createClock(parseSimulation('?at=2026-12-25T21:30&speed=600'), () => real)
    real += 1000 // 1 s real = 10 min
    expect(clock()).toEqual(new Date(2026, 11, 25, 21, 40))
  })

  it('speed sozinho parte de agora', () => {
    let real = 1_000_000
    const clock = createClock(parseSimulation('?speed=60'), () => real)
    real += 1000
    expect(clock().getTime()).toBe(1_000_000 + 60_000)
  })

  it('valores inválidos', () => {
    expect(parseSimulation('?at=ontem')).toEqual({ start: null, speed: 1 })
    expect(parseSimulation('?speed=-5').speed).toBe(0)
    expect(parseSimulation('?speed=1e9').speed).toBe(100_000)
  })
})
