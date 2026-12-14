import { describe, expect, it } from 'vitest'
import { cpuHeat, desertCover, desertSky, desertWeather, duneCrests, duneShadeFaces } from './desert'
import { classifyWeather, presetWeather, type Climate } from './weather'

const scene = (climate: Climate) => classifyWeather(presetWeather(climate), { sunAltitude: 30, hour: 13 }, true)
const noon = { hour: 13, day: true, cpu: null, rainRecently: false }

describe('clima no deserto', () => {
  it('chuva vira virga, sem chuva no chão; tempestade vira tempestade de areia', () => {
    const rain = desertWeather(scene('rain'), noon)
    expect(rain.virga).toBeGreaterThan(0)
    expect(rain.sandstorm).toBe(false)
    expect(rain.wetSand).toBeGreaterThan(0)
    expect(rain.mirage).toBe(0)

    const storm = desertWeather(scene('storm'), noon)
    expect(storm.sandstorm).toBe(true)
    expect(storm.dust).toBe(1)
    expect(desertCover(storm)).toBeGreaterThan(0.8)
  })

  it('nublado vira poeira; neblina vira névoa baixa; neve e geada viram geada nas cristas', () => {
    expect(desertWeather(scene('cloudy'), noon).dust).toBeGreaterThanOrEqual(0.45)
    expect(desertWeather(scene('fog'), noon).mist).toBeGreaterThan(0)
    expect(desertWeather(scene('snow'), noon).frost).toBe(true)
  })

  it('miragem ao meio-dia com sol, forte no calor e com a CPU alta; nunca à noite', () => {
    expect(desertWeather(null, noon).mirage).toBe(0.5)
    expect(desertWeather(scene('heat'), noon).mirage).toBe(1)
    expect(desertWeather(null, { ...noon, cpu: 100 }).mirage).toBeCloseTo(0.9)
    expect(desertWeather(null, { ...noon, hour: 8 }).mirage).toBe(0)
    expect(desertWeather(scene('heat'), { ...noon, day: false }).mirage).toBe(0)
    expect(cpuHeat(50)).toBe(0)
    expect(cpuHeat(null)).toBe(0)
  })

  it('flores depois da chuva e redemoinhos com poucas nuvens ou vento', () => {
    expect(desertWeather(null, { ...noon, rainRecently: true }).bloom).toBe(true)
    expect(desertWeather(scene('rainbow'), noon).bloom).toBe(true)
    expect(desertWeather(scene('partly'), noon).devils).toBe(true)
    expect(desertWeather(null, noon).devils).toBe(false)
  })

  it('o resto da cena não desenha nuvens, chuva, neve, neblina nem arco-íris', () => {
    for (const climate of ['rain', 'storm', 'snow', 'fog', 'rainbow', 'cloudy'] as Climate[]) {
      const sky = desertSky(scene(climate))
      expect(sky).toMatchObject({ clouds: 0, overcast: 0, rain: 0, snow: 0, fog: 0, hail: false, rainbow: false, strongWind: false })
    }
    expect(desertSky(scene('storm')).lightning).toBe(scene('storm').lightning)
    expect(desertSky(scene('rain')).lightning).toBe(false)
  })
})

describe('faces das dunas', () => {
  it('acha as cristas de cada camada', () => {
    expect(duneCrests(0).map((c) => c.x)).toEqual([420, 1300])
    expect(duneCrests(1).map((c) => c.x)).toEqual([520])
    expect(duneCrests(2).map((c) => c.x)).toEqual([640])
  })

  it('a sombra fica do lado oposto ao sol', () => {
    expect(duneShadeFaces(1, 100)).toEqual([{ crest: 520, trough: 1020 }])
    expect(duneShadeFaces(1, 1300)).toEqual([{ crest: 520, trough: 0 }])
  })
})
