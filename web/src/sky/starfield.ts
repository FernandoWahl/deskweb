// Céu estrelado de verdade: estrelas, constelações, planetas e Via Láctea na posição real para o lugar e a hora.
//
// As estrelas (até a magnitude 5) e as linhas das constelações vêm de starData.ts (ver THIRD_PARTY.md);
// os planetas, da astronomy-engine. A projeção é panorâmica (cilíndrica): altura vira y, do horizonte do arco
// do sol (baseY) até o zênite na borda de cima; direção vira x, ±HALF_SPAN graus a partir do centro.
// A do sol e da lua (skypath.ts) comprime perto do zênite e dobra o que fica atrás de quem olha; com milhares
// de pontos isso aparecia como uma Via Láctea em X. A cena olha para o equador celeste (norte no hemisfério
// sul, sul no norte), com o nascente à esquerda.

import { Body, Equator, Horizon, Illumination, Observer, SiderealTime } from 'astronomy-engine'
import type { Location } from './astro'
import { STAR_COLORS, seeded, type Arc } from './geometry'
import type { Landscape } from './landscapes'
import { CONSTELLATIONS, STARS } from './starData'

const DEG = Math.PI / 180
const clamp01 = (v: number) => Math.min(1, Math.max(0, v))

export interface Horizontal {
  altitude: number
  azimuth: number
}

/** Hora sideral local em graus (0–360). */
export function localSiderealDegrees(date: Date, longitude: number): number {
  return (((SiderealTime(date) * 15 + longitude) % 360) + 360) % 360
}

/** Coordenadas equatoriais (graus) para altura e azimute (do norte, no sentido horário). */
export function toHorizon(ra: number, dec: number, lst: number, latitude: number): Horizontal {
  const ha = (lst - ra) * DEG
  const d = dec * DEG
  const lat = latitude * DEG
  const altitude = Math.asin(Math.sin(d) * Math.sin(lat) + Math.cos(d) * Math.cos(lat) * Math.cos(ha)) / DEG
  const az = Math.atan2(-Math.cos(d) * Math.sin(ha), Math.sin(d) * Math.cos(lat) - Math.cos(d) * Math.sin(lat) * Math.cos(ha)) / DEG
  return { altitude, azimuth: (az + 360) % 360 }
}

/** Arco das estrelas: mesmo centro e horizonte do arco do sol; o zênite fica na borda de cima da tela. */
export function starArc(arc: Arc): Arc {
  return { cx: arc.cx, baseY: arc.baseY, radius: Math.max(arc.radius, arc.baseY) }
}

/** Graus de azimute de cada lado do centro que cabem na largura da tela. */
export const HALF_SPAN = 95

export interface ScreenPoint {
  x: number
  y: number
  /** 0–1: some abaixo do horizonte, atrás de quem olha e perto do chão (extinção). */
  visible: number
}

export function project(h: Horizontal, latitude: number, arc: Arc): ScreenPoint {
  const south = latitude >= 0
  const facing = south ? 180 : 0
  const daz = ((((h.azimuth - facing) % 360) + 540) % 360) - 180
  // Olhando para o sul, o leste (daz −90) fica à esquerda; olhando para o norte, espelha.
  const x = arc.cx + (south ? 1 : -1) * daz * (arc.cx / HALF_SPAN)
  const y = arc.baseY * (1 - Math.max(0, h.altitude) / 90)
  // Perto do horizonte a luz atravessa muito ar: a estrela apaga nos últimos ~8°.
  const extinction = clamp01(h.altitude / 8)
  return { x, y, visible: h.altitude < 0 ? 0 : extinction }
}

/** Graus de céu para px na horizontal (raio das manchas da Via Láctea). */
export function pxPerDegree(arc: Arc): number {
  return arc.cx / HALF_SPAN
}

// ——— Poluição luminosa e luar ———

/** Magnitude limite com céu escuro por paisagem: cidade e estação quase sem estrelas; deserto e gelo, o céu todo. */
const DARK_LIMIT: Partial<Record<Landscape, number>> = { city: 2.9, station: 3.3, dunes: 5.0, glacier: 5.0 }
const DEFAULT_LIMIT = 4.4

/**
 * Estrela mais fraca que aparece: cai com o luar (lua cheia alta apaga ~1,3 magnitude) e no crepúsculo.
 * `night` é o nível de noite da paleta (0 de dia, 1 noite fechada).
 */
export function limitingMagnitude(landscape: Landscape, moonLight: number, night: number): number {
  return (DARK_LIMIT[landscape] ?? DEFAULT_LIMIT) - 1.3 * clamp01(moonLight) - 2.6 * (1 - clamp01(night))
}

const MILKY_WAY: Partial<Record<Landscape, number>> = { city: 0, station: 0, dunes: 1, glacier: 1, field: 0.6, forest: 0.55 }

/** Força da Via Láctea (0–1): some na cidade, forte no deserto e no gelo, apaga com o luar e no crepúsculo. */
export function milkyWayStrength(landscape: Landscape, moonLight: number, night: number): number {
  const base = MILKY_WAY[landscape] ?? 0.45
  return base * (1 - clamp01(moonLight)) ** 2 * clamp01((night - 0.6) / 0.4) ** 2
}

// ——— Estrelas ———

export interface StarDot extends ScreenPoint {
  mag: number
  /** Raio em px. */
  r: number
  /** Brilho 0–1 (já com extinção). */
  alpha: number
  color: string
}

const COLORS = STAR_COLORS.map((c) => c.color)

/** Raio e brilho pela magnitude, relativos à mais fraca visível (`limit`). */
export function starLook(mag: number, limit: number): { r: number; alpha: number } {
  const above = limit - mag
  return { r: Math.min(2.8, 0.55 + Math.max(0, above) * 0.42), alpha: clamp01(0.22 + above / 3.2) }
}

export function projectStars(date: Date, location: Location, arc: Arc, limit: number): StarDot[] {
  const lst = localSiderealDegrees(date, location.lon)
  const dots: StarDot[] = []
  for (let i = 0; i < STARS.length; i += 4) {
    const mag = STARS[i + 2]!
    if (mag > limit) break // ordenadas por brilho
    const h = toHorizon(STARS[i]!, STARS[i + 1]!, lst, location.lat)
    if (h.altitude < 0) continue
    const p = project(h, location.lat, arc)
    if (p.visible <= 0.01) continue
    const look = starLook(mag, limit)
    dots.push({ ...p, mag, r: look.r, alpha: look.alpha * p.visible, color: COLORS[STARS[i + 3]!] ?? '#ffffff' })
  }
  return dots
}

// ——— Constelações ———

export interface ConstellationShape {
  id: string
  name: ConstellationNames
  /** Traços em SVG (só os pedaços acima do horizonte). */
  path: string
  label: { x: number; y: number } | null
}

type ConstellationNames = (typeof CONSTELLATIONS)[number]['name']

/** Nome no idioma da página; latim se faltar. */
export function constellationName(names: ConstellationNames, language: string): string {
  const key = language.slice(0, 2) as keyof ConstellationNames
  return names[key] ?? names.la
}

export function projectConstellations(date: Date, location: Location, arc: Arc): ConstellationShape[] {
  const lst = localSiderealDegrees(date, location.lon)
  const shapes: ConstellationShape[] = []
  const labelled = new Set<string>()
  for (const c of CONSTELLATIONS) {
    let path = ''
    for (const line of c.lines) {
      let last: ScreenPoint | null = null
      for (let i = 0; i < line.length; i += 2) {
        const h = toHorizon(line[i]!, line[i + 1]!, lst, location.lat)
        const p = project(h, location.lat, arc)
        if (h.altitude < 2) {
          last = null
          continue
        }
        // Perto do zênite o azimute dá voltas: um traço que atravessaria a tela é cortado.
        const pen = last !== null && Math.abs(p.x - last.x) < arc.cx * 0.5
        path += `${pen ? 'L' : 'M'}${p.x.toFixed(1)} ${p.y.toFixed(1)}`
        last = p
      }
    }
    if (!path.includes('L')) continue
    const lh = toHorizon(c.label[0], c.label[1], lst, location.lat)
    const lp = project(lh, location.lat, arc)
    // A Serpente vem em dois pedaços (cabeça e cauda): um nome só.
    const label = lh.altitude > 6 && lp.visible > 0.5 && !labelled.has(c.id) ? { x: lp.x, y: lp.y } : null
    if (label) labelled.add(c.id)
    shapes.push({ id: c.id, name: c.name, path, label })
  }
  return shapes
}

// ——— Planetas ———

export const PLANETS = [
  { body: Body.Venus, id: 'venus', color: '#fffaf0' },
  { body: Body.Jupiter, id: 'jupiter', color: '#fff0d8' },
  { body: Body.Mars, id: 'mars', color: '#ffb08a' },
  { body: Body.Saturn, id: 'saturn', color: '#ffe6ae' },
  { body: Body.Mercury, id: 'mercury', color: '#efe2cc' },
] as const

export type PlanetId = (typeof PLANETS)[number]['id']

export interface PlanetDot extends ScreenPoint {
  id: PlanetId
  mag: number
  r: number
  alpha: number
  color: string
  altitude: number
}

/** Posição e brilho dos planetas visíveis a olho nu; `limit` como nas estrelas (crepúsculo e luar). */
export function projectPlanets(date: Date, location: Location, arc: Arc, limit: number): PlanetDot[] {
  const observer = new Observer(location.lat, location.lon, 0)
  const dots: PlanetDot[] = []
  for (const planet of PLANETS) {
    const mag = Illumination(planet.body, date).mag
    // Planeta brilha firme: Vênus e Júpiter aparecem ainda no crepúsculo, antes das estrelas.
    if (mag > limit + 0.6) continue
    const eq = Equator(planet.body, date, observer, true, true)
    const hor = Horizon(date, observer, eq.ra, eq.dec, 'normal')
    if (hor.altitude < 0) continue
    const p = project({ altitude: hor.altitude, azimuth: hor.azimuth }, location.lat, arc)
    if (p.visible <= 0.01) continue
    const above = limit + 0.6 - mag
    dots.push({
      ...p,
      id: planet.id,
      mag,
      r: Math.min(3.6, 1.4 + Math.max(0, -mag) * 0.45 + above * 0.12),
      alpha: clamp01(0.45 + above / 3) * p.visible,
      color: planet.color,
      altitude: hor.altitude,
    })
  }
  return dots
}

// ——— Via Láctea ———

/** Polo norte galáctico (J2000) e longitude galáctica do polo celeste. */
const NGP_RA = 192.85948
const NGP_DEC = 27.12825
const NCP_L = 122.93192

/** Galáctica (l, b) → equatorial (AR, dec), em graus. */
export function galacticToEquatorial(l: number, b: number): { ra: number; dec: number } {
  const bd = b * DEG
  const dl = (NCP_L - l) * DEG
  const dg = NGP_DEC * DEG
  const dec = Math.asin(Math.sin(bd) * Math.sin(dg) + Math.cos(bd) * Math.cos(dg) * Math.cos(dl))
  const ra = NGP_RA + Math.atan2(Math.cos(bd) * Math.sin(dl), Math.sin(bd) * Math.cos(dg) - Math.cos(bd) * Math.sin(dg) * Math.cos(dl)) / DEG
  return { ra: ((ra % 360) + 360) % 360, dec: dec / DEG }
}

export interface MilkyWayBlob extends ScreenPoint {
  /** Raio do brilho em px. */
  r: number
  /** Intensidade relativa 0–1 (mais forte no centro da galáxia, em Sagitário). */
  glow: number
}

/** Brilho ao longo da faixa: centro (l = 0) forte, anticentro fraco. */
export function milkyWayGlow(l: number): number {
  const c = Math.cos((l * DEG) / 2) ** 2
  return 0.3 + 0.7 * c ** 1.5
}

const MW_STEP = 3

/** Manchas que somadas formam a faixa: pontos ao longo do equador galáctico, mais largas perto do centro. */
export function projectMilkyWay(date: Date, location: Location, arc: Arc): MilkyWayBlob[] {
  const lst = localSiderealDegrees(date, location.lon)
  const blobs: MilkyWayBlob[] = []
  for (let l = 0; l < 360; l += MW_STEP) {
    const glow = milkyWayGlow(l)
    const width = 5 + 7 * glow ** 2 // graus
    // Ondula um pouco em b, como a faixa real (a fenda escura de Cygnus e a bojo em Sagitário).
    const b = l > 20 && l < 80 ? 1.5 : l < 15 || l > 345 ? -1.5 : 0
    const eq = galacticToEquatorial(l, b)
    const h = toHorizon(eq.ra, eq.dec, lst, location.lat)
    if (h.altitude < -width) continue
    const p = project(h, location.lat, arc)
    if (p.visible <= 0.02) continue
    blobs.push({ ...p, r: width * pxPerDegree(arc), glow })
  }
  return blobs
}

/** Poeira de estrelas fracas na faixa: posições galácticas fixas (sementes), projetadas a cada hora. */
const MW_SPECKS = (() => {
  const rand = seeded(2027)
  return Array.from({ length: 700 }, () => {
    const l = rand() * 360
    const spread = (5 + 7 * milkyWayGlow(l) ** 2) * 0.55
    const b = (rand() + rand() + rand() - 1.5) * spread
    return { ...galacticToEquatorial(l, b), a: 0.25 + rand() * 0.5 }
  })
})()

export function projectMilkyWaySpecks(date: Date, location: Location, arc: Arc): Array<ScreenPoint & { a: number }> {
  const lst = localSiderealDegrees(date, location.lon)
  const out: Array<ScreenPoint & { a: number }> = []
  for (const s of MW_SPECKS) {
    const h = toHorizon(s.ra, s.dec, lst, location.lat)
    if (h.altitude < 0) continue
    const p = project(h, location.lat, arc)
    if (p.visible > 0.02) out.push({ ...p, a: s.a * p.visible })
  }
  return out
}

// ——— Modo das constelações ———

/** `sometimes`: uma constelação acende sozinha de vez em quando (e todas no modo interação). */
export type ConstellationMode = 'never' | 'sometimes' | 'interaction' | 'always'
export const CONSTELLATION_MODES: readonly ConstellationMode[] = ['never', 'sometimes', 'interaction', 'always']

export function parseConstellationMode(value: unknown, fallback: ConstellationMode = 'interaction'): ConstellationMode {
  return CONSTELLATION_MODES.includes(value as ConstellationMode) ? (value as ConstellationMode) : fallback
}

export function showConstellations(mode: ConstellationMode, interactive: boolean): boolean {
  return mode === 'always' || ((mode === 'interaction' || mode === 'sometimes') && interactive)
}

/** Modo "de vez em quando": quanto tempo a constelação fica acesa e a espera até a próxima (2 a 6 min). */
export const SPOTLIGHT_SECONDS = 30
export function spotlightDelaySeconds(rand: () => number = Math.random): number {
  return 120 + rand() * 240
}

/**
 * Escolhe uma constelação com nome à vista (bem acima do horizonte), sem repetir a anterior quando há outra.
 * Com `size`, só as que têm o nome longe das bordas da tela (para não acender uma cortada).
 */
export function pickSpotlight(
  shapes: readonly { id: string; label: { x: number; y: number } | null }[],
  previous: string | null,
  rand: () => number = Math.random,
  size?: { width: number; height: number },
): string | null {
  const inside = (l: { x: number; y: number }) => !size || (l.x > size.width * 0.12 && l.x < size.width * 0.88 && l.y > size.height * 0.1)
  const ids = [...new Set(shapes.filter((s) => s.label && inside(s.label)).map((s) => s.id))]
  const choices = ids.length > 1 ? ids.filter((id) => id !== previous) : ids
  if (!choices.length) return null
  return choices[Math.min(choices.length - 1, Math.floor(rand() * choices.length))]!
}
