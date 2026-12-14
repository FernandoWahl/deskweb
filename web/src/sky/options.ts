import type { DeskContext, PageSettings, WeatherSnapshot } from '../deskweb/types'
import type { Location } from './astro'
import { DEFAULT_LOCATION, parseLocation } from './text'
import { DEFAULT_LANDSCAPE, parseLandscape, type Landscape } from './landscapes'
import { parseSeason, type Season } from './life'
import { parseClimate, presetWeather } from './weather'
import { t } from '../i18n/messages'

export interface SkyOptions {
  location: Location
  info: boolean
  infoBottom: number
  /** "Tela 1 · Mesa 2 de 3", ou null para não mostrar. */
  contextLabel: string | null
  /** Hora, data e cidade no alto. */
  clock: boolean
  date: boolean
  place: boolean
  landscape: Landscape
  /** Pontilhado do caminho do sol. */
  sunPath: boolean
  /** Tempo atual; `forced` quando veio de `?weather=` (ignora hora e sol). Null sem clima. */
  weather: { snapshot: WeatherSnapshot; forced: boolean } | null
  /** Chuva, nuvens, neve etc. na cena. */
  weatherEffects: boolean
  /** Item "Tempo" na faixa de informações. */
  weatherInfo: boolean
  /** `?season=` força a estação (para testar neve nos picos, folhas no outono...). */
  season: Season | null
}

const DEFAULT_INFO_BOTTOM = 90

/**
 * Junta os ajustes do DeskWeb (`window.deskweb.settings`) com a URL.
 * `lat`/`lon`/`city` e `landscape` digitados na URL vencem (útil para testar); sem eles, vale o que foi salvo nos Ajustes.
 */
export function resolveOptions(search: string, context: DeskContext | null): SkyOptions {
  const params = new URLSearchParams(search)
  const settings: Partial<PageSettings> = context?.settings ?? {}
  const fromUrl = params.has('lat') && params.has('lon')
  const hasSaved = Number.isFinite(settings.latitude) && Number.isFinite(settings.longitude)

  const location = fromUrl || !hasSaved
    ? parseLocation(search)
    : { lat: settings.latitude!, lon: settings.longitude!, city: settings.city ?? DEFAULT_LOCATION.city }

  const showText = flag(params.get('text'))

  return {
    location,
    info: flag(params.get('info')) ?? showText ?? settings.info ?? true,
    infoBottom: Number.isFinite(settings.infoBottom) ? settings.infoBottom! : DEFAULT_INFO_BOTTOM,
    contextLabel: showText === false ? null : context && settings.skyContext ? contextLabel(context) : null,
    clock: flag(params.get('clock')) ?? showText ?? settings.skyClock ?? true,
    date: flag(params.get('date')) ?? showText ?? settings.skyDate ?? true,
    place: flag(params.get('place')) ?? showText ?? settings.skyPlace ?? true,
    landscape: parseLandscape(params.get('landscape')) ?? parseLandscape(settings.landscape) ?? DEFAULT_LANDSCAPE,
    sunPath: flag(params.get('sunpath')) ?? settings.sunPath ?? true,
    weather: resolveWeather(params, context),
    weatherEffects: flag(params.get('effects')) ?? (params.has('weather') || (settings.weatherEffects ?? true)),
    weatherInfo: settings.weatherInfo ?? true,
    season: parseSeason(params.get('season')),
  }
}

const flag = (value: string | null): boolean | null => (value === '1' ? true : value === '0' ? false : null)

/** `?weather=rain` (e `&temp=`) vence; senão, o tempo que o app mandou, se o clima estiver ligado. */
function resolveWeather(params: URLSearchParams, context: DeskContext | null): SkyOptions['weather'] {
  const climate = parseClimate(params.get('weather'))
  if (climate) {
    const snapshot = presetWeather(climate)
    const temp = Number.parseFloat(params.get('temp') ?? '')
    return { snapshot: Number.isFinite(temp) ? { ...snapshot, temperature: temp } : snapshot, forced: true }
  }
  const live = context?.settings?.weather ? context.weather : null
  return live ? { snapshot: live, forced: false } : null
}

export function contextLabel(context: DeskContext): string {
  const screen = t('Tela {n}', { n: context.screen.index })
  const space = context.space
  if (!space) return screen
  if (space.fullscreen) return t('{screen} · tela cheia', { screen })
  if (space.index == null) return screen
  return space.count
    ? t('{screen} · Mesa {n} de {count}', { screen, n: space.index, count: space.count })
    : t('{screen} · Mesa {n}', { screen, n: space.index })
}
