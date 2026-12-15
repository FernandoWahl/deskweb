import { describe, expect, it } from 'vitest'
import { compareSearch, frameSrc } from './compare'

describe('Lab › Comparar', () => {
  it('troca só o clima e a hora pedidos, no dia que o lado A usa', () => {
    const b = new URLSearchParams(compareSearch('?weather=partly&at=2026-12-14T11:00&season=winter', { climate: 'storm', time: '18:30' }))
    expect(b.get('weather')).toBe('storm')
    expect(b.get('at')).toBe('2026-12-14T18:30')
    expect(b.get('season')).toBe('winter')
  })

  it('sem escolha, o lado B fica igual ao A; hora inválida é ignorada', () => {
    const a = '?weather=rain'
    expect(new URLSearchParams(compareSearch(a, { climate: '', time: '' })).get('weather')).toBe('rain')
    expect(new URLSearchParams(compareSearch(a, { climate: '', time: '7h' })).has('at')).toBe(false)
  })

  it('sem hora no A, usa o dia de hoje', () => {
    const b = new URLSearchParams(compareSearch('', { climate: '', time: '06:05' }, new Date(2026, 0, 2)))
    expect(b.get('at')).toBe('2026-01-02T06:05')
  })

  it('o iframe abre o Lab sem painel e com a query do lado', () => {
    const src = new URL(frameSrc('?tab=wallpaper&wallpaper=ceu-mar&cmp=1&sky=x', 'weather=storm'), 'http://lab/')
    expect(src.searchParams.get('embed')).toBe('1')
    expect(src.searchParams.get('sky')).toBe('weather=storm')
    expect(src.searchParams.get('wallpaper')).toBe('ceu-mar')
    expect(src.searchParams.has('cmp')).toBe(false)
  })
})
