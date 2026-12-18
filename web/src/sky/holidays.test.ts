import { describe, expect, it } from 'vitest'
import {
  NO_FESTIVE,
  festiveFor,
  isChristmasEve,
  isChristmasSeason,
  isNewYear,
  isSantaHour,
  newYearCountdown,
  parseHolidayOverride,
  shouldSpawnSanta,
} from './holidays'
import { parseDebugOverrides } from './debug'

const at = (iso: string) => new Date(iso)

describe('datas comemorativas', () => {
  it('temporada de Natal vai de 15/12 a 6/1 (Dia de Reis)', () => {
    expect(isChristmasSeason(at('2026-12-14T23:59'))).toBe(false)
    expect(isChristmasSeason(at('2026-12-15T00:00'))).toBe(true)
    expect(isChristmasSeason(at('2027-01-06T22:00'))).toBe(true)
    expect(isChristmasSeason(at('2027-01-07T00:00'))).toBe(false)
  })

  it('noite de Natal: 24/12 das 18h até 25/12 às 6h; Papai Noel garantido das 23h30 à 0h30', () => {
    expect(isChristmasEve(at('2026-12-24T17:59'))).toBe(false)
    expect(isChristmasEve(at('2026-12-24T18:00'))).toBe(true)
    expect(isChristmasEve(at('2026-12-25T05:59'))).toBe(true)
    expect(isChristmasEve(at('2026-12-25T06:00'))).toBe(false)
    expect(isSantaHour(at('2026-12-24T23:29'))).toBe(false)
    expect(isSantaHour(at('2026-12-24T23:30'))).toBe(true)
    expect(isSantaHour(at('2026-12-25T00:29'))).toBe(true)
    expect(isSantaHour(at('2026-12-25T00:30'))).toBe(false)
  })

  it('Réveillon: fogos de 23h50 a 0h40 e contagem regressiva no último minuto', () => {
    expect(isNewYear(at('2026-12-31T23:49'))).toBe(false)
    expect(isNewYear(at('2026-12-31T23:50'))).toBe(true)
    expect(isNewYear(at('2027-01-01T00:39'))).toBe(true)
    expect(isNewYear(at('2027-01-01T00:40'))).toBe(false)
    expect(newYearCountdown(at('2026-12-31T23:58:59'))).toBeNull()
    expect(newYearCountdown(at('2026-12-31T23:59:00'))).toBe(60)
    expect(newYearCountdown(at('2026-12-31T23:59:50'))).toBe(10)
    expect(newYearCountdown(at('2027-01-01T00:00:00'))).toBeNull()
    expect(festiveFor(at('2027-01-01T00:05')).happyNewYear).toBe(true)
    expect(festiveFor(at('2027-01-01T00:10')).happyNewYear).toBe(false)
  })

  it('a opção desligada tira tudo; o Debug força uma data ou nenhuma', () => {
    const xmas = at('2026-12-24T23:40')
    expect(festiveFor(xmas)).toMatchObject({ christmas: true, christmasEve: true, newYear: false })
    expect(festiveFor(xmas, false)).toEqual(NO_FESTIVE)
    expect(festiveFor(at('2026-07-10T21:00'), false, 'christmas').christmas).toBe(true)
    expect(festiveFor(at('2026-07-10T21:00'), true, 'newyear')).toMatchObject({ newYear: true, christmas: true })
    expect(festiveFor(xmas, true, 'none')).toEqual(NO_FESTIVE)
    expect(parseHolidayOverride('christmaseve')).toBe('christmaseve')
    expect(parseHolidayOverride('carnaval')).toBe('auto')
    expect(parseDebugOverrides('?holiday=newyear').holiday).toBe('newyear')
  })

  it('Papai Noel: certo uma vez perto da meia-noite de 24; raro no resto da temporada; nunca fora dela', () => {
    const eve = at('2026-12-24T23:45')
    const f = festiveFor(eve)
    expect(shouldSpawnSanta(f, eve, false, () => 0.99)).toBe(true)
    expect(shouldSpawnSanta(f, eve, true, () => 0.99)).toBe(false)
    const season = at('2026-12-20T22:00')
    expect(shouldSpawnSanta(festiveFor(season), season, false, () => 0.99)).toBe(false)
    expect(shouldSpawnSanta(festiveFor(season), season, false, () => 0.001)).toBe(true)
    const july = at('2026-07-20T22:00')
    expect(shouldSpawnSanta(festiveFor(july), july, false, () => 0)).toBe(false)
  })
})
