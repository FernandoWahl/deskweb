import { describe, expect, it } from 'vitest'
import type { DeskContext } from '../deskweb/types'
import { contextLabel, resolveOptions } from './options'

const ctx = (settings: Partial<DeskContext['settings']>, space: DeskContext['space'] = { index: 2, count: 3, fullscreen: false }) =>
  ({ screen: { id: 'x', name: 'Mac', index: 1 }, space, interactive: false, settings }) as DeskContext

describe('resolveOptions', () => {
  it('fora do DeskWeb: URL ou padrão', () => {
    expect(resolveOptions('', null)).toEqual({
      location: { lat: -23.5505, lon: -46.6333, city: 'São Paulo' },
      info: true,
      infoBottom: 90,
      contextLabel: null,
      clock: true,
      date: true,
      place: true,
      landscape: 'mountains',
      sunPath: true,
      weather: null,
      weatherEffects: true,
      weatherInfo: true,
      season: null,
    })
  })

  it('pontilhado do sol: URL vence o ajuste', () => {
    expect(resolveOptions('', ctx({ sunPath: false })).sunPath).toBe(false)
    expect(resolveOptions('?sunpath=1', ctx({ sunPath: false })).sunPath).toBe(true)
    expect(resolveOptions('?sunpath=0', null).sunPath).toBe(false)
  })

  it('clima: só com o ajuste ligado, ou forçado na URL', () => {
    const weather = { temperature: 18, code: 63, windSpeed: 5, windGusts: 9, isDay: true, rainRecently: false, updatedAt: 'x' }
    const live = (on: boolean) => ({ ...ctx({ weather: on }), weather }) as DeskContext
    expect(resolveOptions('', live(false)).weather).toBeNull()
    expect(resolveOptions('', live(true)).weather).toEqual({ snapshot: weather, forced: false })
    const forced = resolveOptions('?weather=snow&temp=-5', live(true))
    expect(forced.weather).toMatchObject({ forced: true, snapshot: { code: 73, temperature: -5 } })
    expect(resolveOptions('?weather=tornado', null).weather).toBeNull()
    // Forçar na URL liga os efeitos, a menos que `effects=0`.
    expect(resolveOptions('?weather=rain', ctx({ weatherEffects: false })).weatherEffects).toBe(true)
    expect(resolveOptions('?weather=rain&effects=0', null).weatherEffects).toBe(false)
  })

  it('estação forçada na URL', () => {
    expect(resolveOptions('?season=winter', null).season).toBe('winter')
    expect(resolveOptions('?season=monsoon', null).season).toBeNull()
  })

  it('usa a cidade e os ajustes salvos no DeskWeb', () => {
    const o = resolveOptions('', ctx({ city: 'Curitiba', latitude: -25.43, longitude: -49.27, info: false, infoBottom: 120, skyContext: true }))
    expect(o.location).toEqual({ lat: -25.43, lon: -49.27, city: 'Curitiba' })
    expect(o.info).toBe(false)
    expect(o.infoBottom).toBe(120)
    expect(o.contextLabel).toBe('Tela 1 · Mesa 2 de 3')
  })

  it('lat/lon na URL vencem os ajustes (teste)', () => {
    const o = resolveOptions('?lat=64.1&lon=-21.9&city=Reykjavik', ctx({ city: 'Curitiba', latitude: -25.43, longitude: -49.27 }))
    expect(o.location.city).toBe('Reykjavik')
  })

  it('etiqueta só com skyContext ligado', () => {
    expect(resolveOptions('', ctx({ skyContext: false })).contextLabel).toBeNull()
  })
})

describe('contextLabel', () => {
  it('tela cheia e sem mesa', () => {
    expect(contextLabel(ctx({}, { fullscreen: true }))).toBe('Tela 1 · tela cheia')
    expect(contextLabel({ ...ctx({}), space: undefined })).toBe('Tela 1')
  })
})

describe('paisagem', () => {
  const withLandscape = (landscape: string) =>
    ({ screen: { index: 1 }, settings: { landscape } }) as unknown as import('../deskweb/types').DeskContext

  it('vem dos ajustes, e a URL vence', async () => {
    const { resolveOptions } = await import('./options')
    expect(resolveOptions('', null).landscape).toBe('mountains')
    expect(resolveOptions('', withLandscape('sea')).landscape).toBe('sea')
    expect(resolveOptions('?landscape=city', withLandscape('sea')).landscape).toBe('city')
    expect(resolveOptions('?landscape=xyz', withLandscape('forest')).landscape).toBe('forest')
    expect(resolveOptions('', withLandscape('xyz')).landscape).toBe('mountains')
  })
  it('desliga hora, data, cidade e faixa inferior pelos ajustes ou pela URL (inclusive com text=0)', () => {
    const ctx = { settings: { skyClock: false, skyDate: true, skyPlace: false } } as never
    expect(resolveOptions('', ctx)).toMatchObject({ clock: false, date: true, place: false, info: true })
    expect(resolveOptions('?clock=1&date=0&info=0', ctx)).toMatchObject({ clock: true, date: false, place: false, info: false })
    expect(resolveOptions('?text=0', null)).toMatchObject({ clock: false, date: false, place: false, info: false })
  })
})
