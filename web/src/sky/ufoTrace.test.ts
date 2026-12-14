import { describe, expect, it } from 'vitest'
import { CROP_CIRCLE_HOURS, hasCropCircle, lastUfoVisit, recordUfoVisit } from './ufoTrace'

describe('rastro do OVNI', () => {
  it('círculo na plantação vale por algumas horas depois da visita', () => {
    const visit = Date.UTC(2026, 11, 13, 2)
    expect(hasCropCircle(null)).toBe(false)
    expect(hasCropCircle(visit, visit + 8 * 3600_000)).toBe(true)
    expect(hasCropCircle(visit, visit + CROP_CIRCLE_HOURS * 3600_000 + 1)).toBe(false)
    expect(hasCropCircle(visit, visit - 1)).toBe(false)
  })

  it('guarda a visita e sobrevive a recarregar', () => {
    recordUfoVisit(1234)
    expect(lastUfoVisit.value).toBe(1234)
    expect(window.localStorage.getItem('deskweb.sky.ufoVisit')).toBe('1234')
  })
})
