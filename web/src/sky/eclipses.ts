// Eclipses de verdade, pela astronomy-engine, para o lugar e a hora da cena.
//
// Solar: a lua passa na frente do sol na posição real (vista do lugar). `coverage` é a fração da área do sol
// coberta; o céu escurece com ela: acima de ~60% acendem as luzes, perto de 90% aparecem as estrelas.
// Lunar: a lua entra na sombra da Terra e fica avermelhada (total) ou escurece em parte (parcial/penumbral).
// Superlua: o tamanho do disco segue a distância real da lua.

import { Body, EclipseKind, Equator, GeoMoon, Horizon, Observer, SearchLunarEclipse, type LunarEclipseInfo } from 'astronomy-engine'
import type { Location } from './astro'
import { culminatesSouth } from './skypath'

const DEG = Math.PI / 180
const KM_PER_AU = 149_597_870.7
const SUN_RADIUS_KM = 696_000
const MOON_RADIUS_KM = 1_737.4
const MEAN_MOON_KM = 384_400
const clamp01 = (v: number) => Math.min(1, Math.max(0, v))

/** Fração da área do círculo de raio `r1` coberta pelo de raio `r2`, centros a `d` (mesma unidade). */
export function overlapFraction(r1: number, r2: number, d: number): number {
  if (d >= r1 + r2) return 0
  if (d <= Math.abs(r1 - r2)) return r2 >= r1 ? 1 : (r2 * r2) / (r1 * r1)
  const a1 = r1 * r1 * Math.acos((d * d + r1 * r1 - r2 * r2) / (2 * d * r1))
  const a2 = r2 * r2 * Math.acos((d * d + r2 * r2 - r1 * r1) / (2 * d * r2))
  const k = 0.5 * Math.sqrt((-d + r1 + r2) * (d + r1 - r2) * (d - r1 + r2) * (d + r1 + r2))
  return (a1 + a2 - k) / (Math.PI * r1 * r1)
}

function unitVector(ra: number, dec: number): [number, number, number] {
  const a = ra * 15 * DEG
  const d = dec * DEG
  return [Math.cos(d) * Math.cos(a), Math.cos(d) * Math.sin(a), Math.sin(d)]
}

export interface SolarEclipse {
  /** 0–1: fração da área do sol coberta. */
  coverage: number
  /** Raio da lua em raios do sol (>1: pode ser total; <1: anular). */
  moonRadius: number
  /** Centro da lua em relação ao do sol, em raios do sol, já na tela da cena (nascente à esquerda). */
  right: number
  up: number
}

/**
 * Eclipse solar visto do lugar, agora (ou null se a lua não encosta no sol). Usa posições topocêntricas:
 * a paralaxe da lua muda muito de um lugar para outro (é por isso que o eclipse é local).
 */
export function solarEclipseAt(date: Date, location: Location): SolarEclipse | null {
  const observer = new Observer(location.lat, location.lon, 0)
  const sun = Equator(Body.Sun, date, observer, true, true)
  const moon = Equator(Body.Moon, date, observer, true, true)
  const su = unitVector(sun.ra, sun.dec)
  const mu = unitVector(moon.ra, moon.dec)
  const sep = Math.acos(Math.min(1, su[0] * mu[0] + su[1] * mu[1] + su[2] * mu[2]))
  const rs = Math.asin(SUN_RADIUS_KM / (sun.dist * KM_PER_AU))
  const rm = Math.asin(MOON_RADIUS_KM / (moon.dist * KM_PER_AU))
  if (sep >= rs + rm) return null
  const sh = Horizon(date, observer, sun.ra, sun.dec, 'normal')
  const mh = Horizon(date, observer, moon.ra, moon.dec, 'normal')
  const dAz = ((((mh.azimuth - sh.azimuth) % 360) + 540) % 360) - 180
  // Mesma convenção do skypath: olhando para o sul, azimute maior fica à direita; olhando para o norte, espelha.
  const side = culminatesSouth(sun.dec, location.lat) ? 1 : -1
  return {
    coverage: overlapFraction(rs, rm, sep),
    moonRadius: rm / rs,
    right: (side * dAz * DEG * Math.cos(sh.altitude * DEG)) / rs,
    up: ((mh.altitude - sh.altitude) * DEG) / rs,
  }
}

/**
 * Quanto o eclipse escurece o céu (0–1). Parcial pequeno quase não se nota; acima de ~60% a luz cai de
 * verdade e na totalidade vira noite (a cena trata como o sol bem abaixo do horizonte).
 */
export function eclipseDarkness(coverage: number): number {
  return clamp01((coverage - 0.55) / 0.43) ** 1.4
}

/** Altura do sol "efetiva" para a paleta do céu: mistura a altura real com a de noite fechada. */
export function eclipsedSunAltitude(altitude: number, darkness: number): number {
  return altitude * (1 - darkness) + -14 * darkness
}

// ——— Lunar ———

export interface LunarEclipse {
  /** 0–1: quanto avermelha (total no meio da totalidade). */
  red: number
  /** 0–1: quanto escurece. */
  dim: number
  kind: 'penumbral' | 'partial' | 'total'
}

let cached: { from: number; info: LunarEclipseInfo } | null = null

/** Próximo eclipse lunar a partir de `date` − 1 dia, guardado até passar (a busca custa alguns ms). */
function lunarAround(date: Date): LunarEclipseInfo {
  const t = date.getTime()
  if (cached && t >= cached.from && t <= cached.info.peak.date.getTime() + 86_400_000) return cached.info
  const from = t - 86_400_000
  const info = SearchLunarEclipse(new Date(from))
  cached = { from, info }
  return info
}

/** Estado do eclipse lunar agora (null fora dele). Vale para qualquer lugar de onde a lua esteja acima do horizonte. */
export function lunarEclipseAt(date: Date): LunarEclipse | null {
  const info = lunarAround(date)
  const minutes = Math.abs(date.getTime() - info.peak.date.getTime()) / 60_000
  if (minutes >= info.sd_penum) return null
  if (info.kind === EclipseKind.Total && minutes < info.sd_total) {
    return { red: 1, dim: 0.72, kind: 'total' }
  }
  if (minutes < info.sd_partial) {
    // Do começo da fase parcial até a totalidade (ou até o máximo de um parcial).
    const span = info.sd_partial - info.sd_total
    const depth = span > 0 ? 1 - (minutes - info.sd_total) / span : 1
    const peak = info.kind === EclipseKind.Total ? 1 : info.obscuration
    const c = clamp01(depth) * peak
    return { red: 0.25 + 0.55 * c, dim: 0.15 + 0.5 * c, kind: info.kind === EclipseKind.Total ? 'total' : 'partial' }
  }
  const penumbra = 1 - (minutes - info.sd_partial) / Math.max(1, info.sd_penum - info.sd_partial)
  return { red: 0, dim: 0.18 * clamp01(penumbra), kind: 'penumbral' }
}

// ——— Superlua ———

/** Distância da lua ao centro da Terra, em km. */
export function moonDistanceKm(date: Date): number {
  return GeoMoon(date).Length() * KM_PER_AU
}

/** Escala do disco da lua pela distância real (perigeu ~1,07; apogeu ~0,93). */
export function moonScale(distanceKm: number): number {
  return MEAN_MOON_KM / distanceKm
}

/** Superlua: cheia (ou quase) perto do perigeu, a menos de 361 mil km. */
export function isSupermoon(illumination: number, distanceKm: number): boolean {
  return illumination > 0.97 && distanceKm < 361_000
}
