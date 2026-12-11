/** Estrela cadente: um risco que cruza parte do céu noturno e some. */
export interface Meteor {
  /** Ponto de partida, em px. */
  x: number
  y: number
  /** Direção em graus (0 = para a direita, positivo = para baixo). */
  angle: number
  /** Comprimento do rastro, em px. */
  length: number
  /** Distância percorrida, em px. */
  travel: number
  /** Duração da passagem, em segundos. */
  duration: number
}

/** Espera entre uma e outra: rara o bastante para ser surpresa. */
export const METEOR_GAP = { min: 20, max: 50 }
/** A primeira vem logo, para não parecer que a noite está parada. */
export const FIRST_METEOR = { min: 5, max: 20 }

const between = (rand: () => number, min: number, max: number) => min + rand() * (max - min)

export function nextMeteorDelay(rand: () => number = Math.random, first = false): number {
  const range = first ? FIRST_METEOR : METEOR_GAP
  return between(rand, range.min, range.max)
}

/**
 * Sorteia uma estrela cadente dentro da parte de cima da tela (acima das montanhas),
 * descendo em diagonal para a esquerda ou para a direita.
 */
export function makeMeteor(width: number, height: number, rand: () => number = Math.random): Meteor {
  const toRight = rand() < 0.5
  const slope = between(rand, 15, 35)
  // Em telas muito largas, a altura limita a distância, para não chegar às montanhas.
  const travel = between(rand, 0.18, 0.32) * Math.min(width, height * 1.6)
  const x = toRight ? between(rand, 0.1, 0.6) * width : between(rand, 0.4, 0.9) * width
  return {
    x,
    y: between(rand, 0.06, 0.3) * height,
    angle: toRight ? slope : 180 - slope,
    length: between(rand, 90, 180),
    travel,
    duration: between(rand, 0.7, 1.3),
  }
}

/** Avião (só na paisagem da cidade): luzes piscando que cruzam o céu devagar. */
export interface Plane {
  y: number
  /** Da esquerda para a direita? */
  toRight: boolean
  /** Duração da travessia, em segundos. */
  duration: number
}

export const PLANE_GAP = { min: 50, max: 120 }

export function nextPlaneDelay(rand: () => number = Math.random): number {
  return between(rand, PLANE_GAP.min, PLANE_GAP.max)
}

export function makePlane(height: number, rand: () => number = Math.random): Plane {
  return {
    y: between(rand, 0.1, 0.35) * height,
    toRight: rand() < 0.5,
    duration: between(rand, 35, 55),
  }
}
