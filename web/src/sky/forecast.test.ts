import { describe, expect, it } from 'vitest'
import type { WeatherSnapshot } from '../deskweb/types'
import { HOUR_WIDTH, parseLocalTime, snapshotAt, timelineChart, timelineDays, timelineHours } from './forecast'

const base: WeatherSnapshot = {
  temperature: 23,
  code: 2,
  windSpeed: 10,
  windGusts: 25,
  isDay: true,
  rainRecently: true,
  updatedAt: '2026-12-18T22:15',
  hourly: [
    { time: '2026-12-18T22:00', temperature: 20, apparent: 21, code: 2, precipitationProbability: 0, precipitation: 0, windSpeed: 8, isDay: false },
    { time: '2026-12-18T23:00', temperature: 19, code: 3, precipitationProbability: 50, windSpeed: 9, isDay: false },
    { time: '2026-12-19T00:00', temperature: 18, code: 61, precipitationProbability: 100, precipitation: 1.2, isDay: false },
    { time: '2026-12-19T01:00', temperature: null, code: 61 },
    { time: 'quebrado', temperature: 18, code: 61 },
  ],
  daily: [{ date: '2026-12-19', max: 26, min: 15 }],
}

describe('previsão na linha do tempo', () => {
  it('lê a hora local', () => {
    expect(parseLocalTime('2026-12-19T07:30')).toEqual(new Date(2026, 11, 19, 7, 30))
    expect(parseLocalTime('2026-12-19')).toEqual(new Date(2026, 11, 19))
    expect(parseLocalTime('x')).toBeNull()
  })

  it('descarta as horas sem hora, temperatura ou condição e completa o que falta', () => {
    const hours = timelineHours(base)
    expect(hours.map((h) => h.time)).toEqual(['2026-12-18T22:00', '2026-12-18T23:00', '2026-12-19T00:00'])
    expect(hours[1]).toMatchObject({ apparent: null, precipitation: 0, precipitationProbability: 50 })
    expect(hours[2]).toMatchObject({ windSpeed: 0, precipitationProbability: 100 })
    expect(timelineHours(null)).toEqual([])
    expect(timelineHours({ ...base, hourly: undefined })).toEqual([])
  })

  it('agrupa os dias e usa máxima e mínima da previsão diária quando existe', () => {
    const days = timelineDays(timelineHours(base), base.daily)
    expect(days.map((d) => [d.key, d.start, d.span, d.max, d.min])).toEqual([
      ['2026-12-18', 0, 2, 20, 19],
      ['2026-12-19', 2, 1, 26, 15],
    ])
  })

  it('desenha a curva, a chuva e a meia-noite', () => {
    const chart = timelineChart(timelineHours(base))
    expect(chart.width).toBe(3 * HOUR_WIDTH)
    expect(chart.temperature.split(' ')).toHaveLength(3)
    expect(chart.rain).toBe('M11 80h8v-16h-8zM21 80h8v-32h-8z')
    expect(chart.midnights).toBe('M20 0V80')
    expect(timelineChart([]).temperature).toBe('')
  })

  it('a hora escolhida vira o tempo da cena', () => {
    const hour = timelineHours(base)[2]!
    expect(snapshotAt(base, hour)).toMatchObject({
      temperature: 18,
      code: 61,
      windSpeed: 0,
      windGusts: 0,
      isDay: false,
      rainRecently: false,
      updatedAt: '2026-12-19T00:00',
    })
  })
})
