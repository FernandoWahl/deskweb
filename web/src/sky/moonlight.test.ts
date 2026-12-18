import { describe, expect, it } from 'vitest'
import { DAY_MOON, MOONLIT, moonVisibility, moonlightLevel, moonlit } from './moonlight'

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

describe('luar', () => {
  it('lua cheia no alto clareia tudo; meia lua bem menos; lua baixa ou escondida quase nada', () => {
    expect(moonlightLevel(1, 1, 60)).toBe(1)
    expect(moonlightLevel(1, 0.5, 60)).toBeCloseTo(0.354, 2)
    expect(moonlightLevel(1, 1, 5)).toBeCloseTo(0.25)
    expect(moonlightLevel(0, 1, 60)).toBe(0)
    expect(moonlightLevel(1, 1, -3)).toBe(0)
  })

  it('mistura as camadas no tom do luar (a da frente menos) e não mexe sem luar', () => {
    const night = ['#141a33', '#0d1226', '#070a17'] as const
    expect(moonlit(night, 0)).toEqual([...night])
    const lit = moonlit(night, 1)
    expect(lit).not.toEqual([...night])
    const brightness = (hex: string) => parseInt(hex.slice(1, 3), 16) + parseInt(hex.slice(3, 5), 16) + parseInt(hex.slice(5, 7), 16)
    lit.forEach((c, i) => expect(brightness(c)).toBeGreaterThan(brightness(night[i]!)))
    expect(brightness(lit[2]!)).toBeLessThan(brightness(MOONLIT[2]))
  })
})
