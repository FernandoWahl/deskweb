import { expect, test } from 'vitest'
import { ago, badgeOf, bulkMessage, catalog, FILTERS, type GalleryEntry, type GalleryView } from './gallery'
import type { LibraryWidget } from './widgets'

const entry = (id: string, local: string | null, status: Partial<GalleryEntry['status']> = {}) =>
  ({ id, name: id, local, status: { installed: !!local, update: false, edited: false, version: null, ...status } }) as GalleryEntry
const widget = (file: string, error?: string) => ({ id: file, file, title: file, screens: 0, error }) as unknown as LibraryWidget

const view = {
  items: [entry('a', 'a.widget.vue'), entry('b', null), entry('c', 'c.widget.vue', { update: true })],
  library: [widget('a.widget.vue'), widget('c.widget.vue'), widget('meu.widget.vue')],
} as GalleryView

test('os da pessoa vêm primeiro e os da galeria não se repetem', () => {
  const items = catalog(view)
  expect(items.map((i) => i.id)).toEqual(['meu.widget.vue', 'a', 'b', 'c'])
  expect(items.map((i) => badgeOf(i).text)).toEqual(['Seu', 'Instalado', 'Não instalado', 'Atualização'])
  expect(FILTERS.map((f) => items.filter(f.keeps).length)).toEqual([4, 3, 1, 1, 1])
})

test('um arquivo com erro mostra o erro', () => {
  expect(badgeOf({ id: 'x', local: widget('x.widget.vue', 'linha 3') }).text).toBe('Erro')
})

test('diz como o download terminou', () => {
  const result = { total: 3, installed: 3, failed: [], stopped: null }
  expect(bulkMessage(result)).toContain('Todos os widgets')
  expect(bulkMessage({ ...result, installed: 1 })).toContain('cancelado: 1 de 3')
  expect(bulkMessage({ ...result, installed: 1, failed: ['A', 'B'] })).toContain('A e B')
  expect(bulkMessage({ ...result, installed: 1, stopped: 'Sem conexão' })).toContain('Sem conexão')
})

test('idade da lista', () => {
  const now = 1_000_000_000_000
  expect(ago(now - 5 * 60_000, now)).toBe('há 5 minutos')
  expect(ago(now - 3 * 3_600_000, now)).toBe('há 3 horas')
  expect(ago(now - 24 * 3_600_000, now)).toBe('ontem')
})
