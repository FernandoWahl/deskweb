import { describe, expect, it } from 'vitest'
import { skyOverrides } from './skyOverride'

describe('skyOverrides', () => {
  it('sem query não força nada (vale o que o papel de parede mandou)', () => {
    expect(skyOverrides('')).toEqual({})
  })

  it('hora e velocidade viram a simulação do SkyScene', () => {
    const out = skyOverrides('?at=2026-12-17T20:30&speed=600')
    expect(out.simulation).toEqual({ start: new Date('2026-12-17T20:30'), speed: 600 })
    expect(Object.keys(out)).toEqual(['simulation'])
  })

  it('clima forçado liga os efeitos; lua, CPU e estação passam para os overrides', () => {
    const out = skyOverrides('?weather=rain&moon=180&cpu=95&season=winter&meteors=often')
    expect(out).toMatchObject({ moonPhaseOverride: 180, cpuOverride: 95, season: 'winter', meteorsOften: true, weatherEffects: true })
    expect((out.weather as { forced: boolean }).forced).toBe(true)
  })

  it('só os textos pedidos são escondidos', () => {
    expect(skyOverrides('?clock=0')).toEqual({ showClock: false })
  })
})
