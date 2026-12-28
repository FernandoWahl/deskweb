import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { readRecords, replaceRecords } from './records'

beforeEach(() => localStorage.clear())
afterEach(() => vi.unstubAllGlobals())

it('leva os registros de qualquer widget e não mexe no resto do armazenamento', () => {
  localStorage.setItem('deskweb.registros.agua', '{"a":1}')
  localStorage.setItem('deskweb.registros.widget-novo', 'x')
  localStorage.setItem('deskweb.kanban.me', 'cache')
  expect(readRecords()).toEqual({ 'deskweb.registros.agua': '{"a":1}', 'deskweb.registros.widget-novo': 'x' })
  replaceRecords({ 'deskweb.registros.cafe': '2' })
  expect(readRecords()).toEqual({ 'deskweb.registros.cafe': '2' })
  expect(localStorage.getItem('deskweb.kanban.me')).toBe('cache')
})

it('sem espaço no meio da troca, volta ao que era', () => {
  const full = Object.create({
    setItem(this: Record<string, string>, key: string, value: string) {
      if (value === 'grande') throw new Error('cheio')
      this[key] = value
    },
    removeItem(this: Record<string, string>, key: string) { delete this[key] },
  })
  full['deskweb.registros.agua'] = 'antes'
  vi.stubGlobal('localStorage', full)
  expect(() => replaceRecords({ 'deskweb.registros.a': '1', 'deskweb.registros.b': 'grande' })).toThrow('cheio')
  expect(readRecords()).toEqual({ 'deskweb.registros.agua': 'antes' })
})
