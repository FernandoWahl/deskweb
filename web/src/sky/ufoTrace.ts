import { ref } from 'vue'

/**
 * Rastro do OVNI: quando ele aparece, guarda a hora (real) da visita. Na manhã seguinte as colinas
 * mostram um círculo na plantação. Fica no localStorage para sobreviver a um recarregamento.
 */
const KEY = 'deskweb.sky.ufoVisit'
/** Por quanto tempo o círculo fica na plantação depois da visita. */
export const CROP_CIRCLE_HOURS = 30

function load(): number | null {
  try {
    const raw = window.localStorage?.getItem(KEY)
    const value = raw ? Number(raw) : Number.NaN
    return Number.isFinite(value) ? value : null
  } catch {
    return null
  }
}

export const lastUfoVisit = ref<number | null>(load())

export function recordUfoVisit(at: number = Date.now()) {
  lastUfoVisit.value = at
  try {
    window.localStorage?.setItem(KEY, String(at))
  } catch {
    // Sem localStorage (modo privado): o rastro vale só até recarregar.
  }
}

export function hasCropCircle(visit: number | null, now: number = Date.now()): boolean {
  return visit !== null && now >= visit && now - visit < CROP_CIRCLE_HOURS * 3600_000
}
