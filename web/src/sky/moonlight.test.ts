import { describe, expect, it } from 'vitest'
import { DAY_MOON, moonVisibility } from './moonlight'

describe('moonVisibility', () => {
  it('de noite: brilho todo', () => {
    expect(moonVisibility(-20, 0.5)).toEqual({ night: 1, disc: 1 })
  })

  it('de dia: pálida, sem halo', () => {
    expect(moonVisibility(40, 0.6)).toEqual({ night: 0, disc: DAY_MOON })
  })

  it('de dia perto da lua nova: some', () => {
    expect(moonVisibility(40, 0.05).disc).toBe(0)
  })

  it('lua nova: nada à noite; lua bem fina, só um pouco', () => {
    expect(moonVisibility(-20, 0)).toEqual({ night: 0, disc: 0 })
    expect(moonVisibility(-20, 0.03).night).toBeCloseTo(0.5)
    expect(moonVisibility(-20, 0.1).night).toBe(1)
  })

  it('no crepúsculo passa da lua de dia para a da noite sem pular', () => {
    const v = moonVisibility(-3, 0.6)
    expect(v.night).toBeCloseTo(0.5)
    expect(v.disc).toBeCloseTo(DAY_MOON)
    expect(moonVisibility(-4.5, 0.6).disc).toBeCloseTo(0.75)
  })
})
