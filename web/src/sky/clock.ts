// Relógio da cena: hora real ou simulada pela URL (?at=2026-12-25T21:30&speed=600).

export interface Simulation {
  /** Momento inicial; null = agora. */
  start: Date | null
  /** Segundos simulados por segundo real: 1 = normal, 0 = parado. */
  speed: number
}

const MAX_SPEED = 100_000

export const isSimulated = (sim: Simulation) => sim.start !== null || sim.speed !== 1

/** `at` sozinho congela naquele momento; `speed` faz o tempo andar a partir de `at` (ou de agora). */
export function parseSimulation(search: string): Simulation {
  const params = new URLSearchParams(search)
  const atText = params.get('at')
  const at = atText ? new Date(atText) : null
  const start = at && !Number.isNaN(at.getTime()) ? at : null

  const speedText = params.get('speed')
  const parsed = speedText === null ? Number.NaN : Number.parseFloat(speedText)
  const speed = Number.isFinite(parsed) ? Math.min(MAX_SPEED, Math.max(0, parsed)) : start ? 0 : 1
  return { start, speed }
}

/** Devolve a função que dá a hora da cena. `realNow` é injetável para testes. */
export function createClock(sim: Simulation, realNow: () => number = Date.now): () => Date {
  if (!isSimulated(sim)) return () => new Date(realNow())
  const realStart = realNow()
  const simStart = sim.start?.getTime() ?? realStart
  return () => new Date(simStart + (realNow() - realStart) * sim.speed)
}
