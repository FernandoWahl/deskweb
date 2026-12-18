// ISS passando no céu: posição real a partir da órbita (TLE do Celestrak, que o app manda em context.iss),
// propagada com o satellite.js. Só aparece como no céu de verdade: acima de ~8°, iluminada pelo sol e com
// o céu do lugar escuro (logo depois do pôr ou antes do nascer do sol).

import { Body, GeoVector } from 'astronomy-engine'
import { ecfToLookAngles, eciToEcf, gstime, propagate, twoline2satrec, type SatRec } from 'satellite.js'
import type { Location } from './astro'

const DEG = Math.PI / 180
const EARTH_RADIUS_KM = 6371
/** Depois disso a órbita prevista erra demais (minutos de atraso): melhor não mostrar. */
export const ISS_STALE_DAYS = 5

export interface OrbitElements {
  name?: string
  line1: string
  line2: string
  fetched?: string
}

export function makeSatrec(elements: OrbitElements | null | undefined, now: Date): SatRec | null {
  if (!elements?.line1?.startsWith('1 ') || !elements.line2?.startsWith('2 ')) return null
  if (elements.line1.length < 69 || elements.line2.length < 69) return null
  if (elements.fetched) {
    const age = (now.getTime() - new Date(elements.fetched).getTime()) / 86_400_000
    if (!(age < ISS_STALE_DAYS)) return null
  }
  try {
    const satrec = twoline2satrec(elements.line1, elements.line2)
    return satrec.error ? null : satrec
  } catch {
    return null
  }
}

export interface IssLook {
  altitude: number
  azimuth: number
  rangeKm: number
  /** Iluminada pelo sol (fora da sombra da Terra). */
  sunlit: boolean
}

/** Onde a ISS está vista do lugar, agora. */
export function issLook(satrec: SatRec, date: Date, location: Location): IssLook | null {
  const pv = propagate(satrec, date)
  if (!pv || typeof pv.position !== 'object') return null
  const ecf = eciToEcf(pv.position, gstime(date))
  const look = ecfToLookAngles({ latitude: location.lat * DEG, longitude: location.lon * DEG, height: 0 }, ecf)
  // Sombra da Terra como um cilindro na direção oposta ao sol (basta para saber se brilha).
  const sun = GeoVector(Body.Sun, date, true)
  const len = Math.hypot(sun.x, sun.y, sun.z)
  const s = [sun.x / len, sun.y / len, sun.z / len] as const
  const r = pv.position
  const along = r.x * s[0] + r.y * s[1] + r.z * s[2]
  const perp = Math.hypot(r.x - along * s[0], r.y - along * s[1], r.z - along * s[2])
  return {
    altitude: look.elevation / DEG,
    azimuth: ((look.azimuth / DEG) % 360 + 360) % 360,
    rangeKm: look.rangeSat,
    sunlit: along > 0 || perp > EARTH_RADIUS_KM,
  }
}

/** Dá para ver: alta o bastante, iluminada e com o céu do lugar escuro. */
export function issVisible(look: IssLook | null, sunAltitude: number): boolean {
  return look !== null && look.altitude > 8 && look.sunlit && sunAltitude < -4
}

/** Brilho 0–1: mais forte alta e perto (a ISS chega a magnitude −3 ou −4). */
export function issBrightness(look: IssLook): number {
  const height = Math.min(1, (look.altitude - 8) / 30)
  const near = Math.min(1, 900 / Math.max(400, look.rangeKm))
  return Math.max(0.35, Math.min(1, 0.4 + 0.6 * height * near))
}

/** Passagem de mentira para o Debug da Cena: 90 s de noroeste a nordeste, passando alto pelo norte. */
export function demoIssLook(date: Date): IssLook {
  const p = (date.getTime() / 1000 / 90) % 1
  return { altitude: 10 + 62 * Math.sin(Math.PI * p), azimuth: (300 + 120 * p) % 360, rangeKm: 500, sunlit: true }
}
