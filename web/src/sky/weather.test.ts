import { describe, expect, it } from 'vitest'
import { CLIMATES, classifyWeather, conditionLabel, parseClimate, presetWeather, weatherSummary } from './weather'
import type { WeatherSnapshot } from '../deskweb/types'

const noon = { sunAltitude: 60, hour: 12 }
const w = (over: Partial<WeatherSnapshot>): WeatherSnapshot => ({
  temperature: 22,
  code: 0,
  windSpeed: 10,
  windGusts: 15,
  isDay: true,
  rainRecently: false,
  updatedAt: '',
  ...over,
})

describe('classifyWeather', () => {
  it('maps WMO codes to the main climate', () => {
    expect(classifyWeather(w({ code: 0 }), noon).climate).toBe('clear')
    expect(classifyWeather(w({ code: 2 }), noon).climate).toBe('partly')
    expect(classifyWeather(w({ code: 3 }), noon).climate).toBe('cloudy')
    expect(classifyWeather(w({ code: 48 }), noon).climate).toBe('fog')
    expect(classifyWeather(w({ code: 53 }), noon)).toMatchObject({ climate: 'drizzle', drizzle: true })
    expect(classifyWeather(w({ code: 61 }), noon)).toMatchObject({ climate: 'rain', label: 'Chuva fraca' })
    expect(classifyWeather(w({ code: 82 }), noon)).toMatchObject({ climate: 'showers', rain: 1 })
    expect(classifyWeather(w({ code: 95 }), noon)).toMatchObject({ climate: 'storm', lightning: true, hail: false })
    expect(classifyWeather(w({ code: 99 }), noon)).toMatchObject({ climate: 'storm', hail: true })
    expect(classifyWeather(w({ code: 75 }), noon).climate).toBe('snow')
  })

  it('wind, heat, frost and rainbow only on dry weather', () => {
    expect(classifyWeather(w({ code: 1, windGusts: 60 }), noon)).toMatchObject({ climate: 'wind', strongWind: true })
    expect(classifyWeather(w({ code: 63, windGusts: 60 }), noon)).toMatchObject({ climate: 'rain', strongWind: true })
    expect(classifyWeather(w({ temperature: 35 }), noon)).toMatchObject({ climate: 'heat', label: 'Calor' })
    expect(classifyWeather(w({ code: 61, temperature: 35 }), noon).heat).toBe(false)
    expect(classifyWeather(w({ temperature: 1 }), { sunAltitude: 5, hour: 6 }).climate).toBe('frost')
    // Geada é de madrugada e manhã cedo.
    expect(classifyWeather(w({ temperature: 1 }), { sunAltitude: 5, hour: 15 }).climate).toBe('clear')
  })

  it('rainbow needs recent rain and a low sun', () => {
    const after = w({ code: 2, rainRecently: true })
    expect(classifyWeather(after, { sunAltitude: 25, hour: 17 }).climate).toBe('rainbow')
    expect(classifyWeather(after, { sunAltitude: 55, hour: 12 }).climate).toBe('partly')
    expect(classifyWeather(after, { sunAltitude: -3, hour: 19 }).climate).toBe('partly')
    expect(classifyWeather(after, { sunAltitude: 55, hour: 12 }, true).climate).toBe('rainbow')
  })

  it('every climate has a preset that classifies back to it', () => {
    for (const c of CLIMATES) expect(classifyWeather(presetWeather(c), noon, true).climate).toBe(c)
  })

  it('wind grows with the gusts and stays between 0 and 1', () => {
    expect(classifyWeather(w({ windGusts: 0 }), noon).wind).toBe(0)
    expect(classifyWeather(w({ windGusts: 38 }), noon).wind).toBeCloseTo(0.5)
    expect(classifyWeather(w({ windGusts: 200 }), noon).wind).toBe(1)
  })
})

describe('texts', () => {
  it('labels and summary', () => {
    expect(conditionLabel(45)).toBe('Neblina')
    expect(conditionLabel(42)).toBe('Tempo indefinido')
    expect(weatherSummary(classifyWeather(w({ code: 3, temperature: 22.6 }), noon))).toBe('23° · Nublado')
  })

  it('parses climates from the URL', () => {
    expect(parseClimate('storm')).toBe('storm')
    expect(parseClimate('tornado')).toBeNull()
    expect(parseClimate(null)).toBeNull()
  })
})
