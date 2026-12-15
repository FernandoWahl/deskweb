// Caminho real dos astros na tela: direção (azimute) e altura de verdade, projetadas no arco do céu.
//
// A cena olha para o lado onde o astro passa no ponto mais alto do dia (norte ou sul) e é espelhada
// quando preciso para o nascente ficar sempre à esquerda. A tela cobre ±HALF_VIEW graus de horizonte,
// comprimidos: o sol de verão, que nasce "atrás" de quem olha, aparece logo depois de nascer.
// Um astro baixo atrás de quem olha (sol da meia-noite, lua circumpolar) some pela borda, esmaecendo.

import type { SkyState } from './astro'
import type { Arc } from './geometry'

/** Altura do horizonte usada no nascer e no pôr (refração + raio do disco), igual à de astro.ts. */
const HORIZON = -0.833
/** Graus de azimute de cada lado do centro da cena que cabem na tela. */
export const HALF_VIEW = 150
const DEG = Math.PI / 180
const SQUEEZE = 90 / HALF_VIEW
/** Onde fica o leste/oeste exato (azimute ±90° do centro): na ponta do arco, como no desenho antigo. */
const EDGE = Math.sin(90 * SQUEEZE * DEG)
/** Faixa de "profundidade" em que o astro esmaece ao passar para trás de quem olha. */
const FADE = 0.08

export interface HorizonPosition {
  /** Graus acima do horizonte. */
  altitude: number
  /** Graus a partir do norte, no sentido horário (90 = leste). */
  azimuth: number
  /** Declinação em graus: decide de que lado (norte ou sul) o astro culmina. */
  declination: number
}

export interface SkyPoint {
  x: number
  y: number
  /** 0–1: 0 abaixo do horizonte ou atrás de quem olha; esmaece na transição. */
  visible: number
  /** Negativo quando o astro está atrás de quem olha (aí `x` dobra de volta e não serve de direção). */
  depth: number
}

const clamp01 = (v: number) => Math.min(1, Math.max(0, v))

/** O astro culmina ao sul do zênite (então a cena olha para o sul)? */
export function culminatesSouth(declination: number, latitude: number): boolean {
  return declination <= latitude
}

export function skyPoint(pos: HorizonPosition, latitude: number, arc: Arc): SkyPoint {
  const south = culminatesSouth(pos.declination, latitude)
  const facing = south ? 180 : 0
  const daz = ((((pos.azimuth - facing) % 360) + 540) % 360) - 180
  const phi = daz * SQUEEZE * DEG
  const alt = pos.altitude * DEG
  // Olhando para o sul, o leste já fica à esquerda; olhando para o norte, espelha.
  const side = south ? 1 : -1
  const xn = (side * Math.sin(phi) * Math.cos(alt)) / EDGE
  const depth = Math.cos(phi) * Math.cos(alt)
  const visible = pos.altitude < HORIZON ? 0 : clamp01((depth + FADE) / FADE)
  return { x: arc.cx + arc.radius * xn, y: arc.baseY - arc.radius * Math.sin(alt), visible, depth }
}

function unit(altitude: number, azimuth: number): Vec {
  const a = altitude * DEG
  const z = azimuth * DEG
  return [Math.cos(a) * Math.sin(z), Math.cos(a) * Math.cos(z), Math.sin(a)] // leste, norte, zênite
}

type Vec = [number, number, number]
const cross = ([ax, ay, az]: Vec, [bx, by, bz]: Vec): Vec => [ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx]
const dot = ([ax, ay, az]: Vec, [bx, by, bz]: Vec) => ax * bx + ay * by + az * bz

/**
 * Para que lado da lua fica o sol, como quem olha para a lua de verdade vê (sem o espelhamento da cena;
 * a cena usa `sceneLimbAngle`):
 * ângulo na tela em graus, 0 = luz da direita, 90 = luz de baixo (y cresce para baixo).
 * É isso que deixa a crescente "deitada" perto do Equador e "em pé" em latitudes altas.
 */
export function brightLimbAngle(moon: Pick<HorizonPosition, 'altitude' | 'azimuth'>, sun: Pick<HorizonPosition, 'altitude' | 'azimuth'>): number {
  const m = unit(moon.altitude, moon.azimuth)
  const s = unit(sun.altitude, sun.azimuth)
  // Direita de quem olha para a lua = m × zênite; perto do zênite, usa o norte como referência.
  let right = cross(m, [0, 0, 1])
  if (Math.hypot(right[0], right[1], right[2]) < 1e-6) right = cross(m, [0, 1, 0])
  const up = cross(right, m)
  return Math.atan2(-dot(s, up), dot(s, right)) / DEG
}

/** Lua baixa: até 12% maior e mais alaranjada abaixo de 10° (a cor é real; o tamanho, a ilusão de todo mundo). */
export function lowMoon(altitude: number): { scale: number; warm: number } {
  const low = clamp01(1 - altitude / 10)
  return { scale: 1 + 0.12 * low, warm: low }
}

export interface MoonPlacement {
  point: { x: number; y: number } | null
  visible: number
  tilt: number | null
  scale: number
  warm: number
}

/** Tudo o que a cena precisa para desenhar a lua grande: ponto, visibilidade, inclinação da luz e lua baixa. */
export function moonPlacement(sky: Pick<SkyState, 'moon' | 'sun'>, latitude: number, arc: Arc): MoonPlacement {
  const p = skyPoint(sky.moon, latitude, arc)
  if (p.visible <= 0) return { point: null, visible: 0, tilt: null, scale: 1, warm: 0 }
  return { point: { x: p.x, y: p.y }, visible: p.visible, tilt: sceneLimbAngle(sky, latitude, arc, p), ...lowMoon(sky.moon.altitude) }
}

/**
 * Para que lado da lua fica o sol na cena. Como a cena pode estar espelhada (nascente sempre à
 * esquerda), a luz aponta para o sol desenhado na tela, mesmo abaixo do horizonte. Com o sol atrás de
 * quem olha (fora da tela), vale a direção real, espelhada junto com a lua.
 */
function sceneLimbAngle(sky: Pick<SkyState, 'moon' | 'sun'>, latitude: number, arc: Arc, moon: SkyPoint): number {
  const sun = skyPoint(sky.sun, latitude, arc)
  if (sun.depth > -0.05) return Math.atan2(sun.y - moon.y, sun.x - moon.x) / DEG
  const real = brightLimbAngle(sky.moon, sky.sun)
  return culminatesSouth(sky.moon.declination, latitude) ? real : 180 - real
}

/** Dia lunar (de uma passagem da lua pelo meridiano à seguinte), em ms. */
const LUNAR_DAY = 24.84 * 3_600_000

/**
 * Lua com a fase forçada no debug: uma lua de fase θ fica θ graus a leste do sol, então passa pelo céu
 * com θ/360 de dia lunar de atraso. Dá o instante em que o sol estava onde essa lua está agora.
 */
export function forcedMoonTime(now: Date, phaseAngle: number): Date {
  const angle = ((phaseAngle % 360) + 360) % 360
  return new Date(now.getTime() - (angle / 360) * LUNAR_DAY)
}

/** O sol na tela: ponto (null se não aparece) e quanto aparece (esmaece atrás de quem olha). */
export function sunPlacement(sky: Pick<SkyState, 'sun'>, latitude: number, arc: Arc): { point: { x: number; y: number } | null; visible: number } {
  const p = skyPoint(sky.sun, latitude, arc)
  return p.visible > 0 ? { point: { x: p.x, y: p.y }, visible: p.visible } : { point: null, visible: 0 }
}

/**
 * Traço SVG pelos pontos visíveis (um segmento por trecho contínuo). Serve para o caminho do sol no dia
 * e para o analema; um salto grande na tela (astro passando por trás) também corta o traço.
 */
export function tracePath(positions: HorizonPosition[], latitude: number, arc: Arc, join = true): string {
  let d = ''
  let last: SkyPoint | null = null
  for (const pos of positions) {
    const p = skyPoint(pos, latitude, arc)
    if (p.visible < 0.5) {
      last = null
      continue
    }
    const jump = last && Math.hypot(p.x - last.x, p.y - last.y) > arc.radius * 0.5
    d += `${join && last && !jump ? 'L' : 'M'}${p.x.toFixed(1)} ${p.y.toFixed(1)} `
    last = p
  }
  return d.trim()
}

/** Pontos visíveis (para o analema, desenhado como contas). */
export function tracePoints(positions: HorizonPosition[], latitude: number, arc: Arc): { x: number; y: number }[] {
  return positions.map((pos) => skyPoint(pos, latitude, arc)).filter((p) => p.visible >= 0.5).map(({ x, y }) => ({ x, y }))
}
