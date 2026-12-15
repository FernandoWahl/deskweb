import { describe, expect, it } from 'vitest'
import { compileEntry, groupOptions, initialValues, isVisible, listEntries, type LabOption } from './catalog'
import { wallpaperEntries, widgetEntries } from './sources'

const load = (text: string) => () => Promise.resolve(text)

describe('listEntries', () => {
  it('segue a ordem do índice, junta arquivos fora dele e ignora itens sem arquivo', () => {
    const entries = listEntries(
      'widget',
      [
        { id: 'b', name: 'B', file: 'b.widget.vue', category: 'mac' },
        { id: 'sumiu', name: 'Sumiu', file: 'sumiu.widget.vue' },
        { id: 'a', name: 'A', file: 'a.widget.vue' },
      ],
      { '../../../gallery/a.widget.vue': load('a'), '../../../gallery/b.widget.vue': load('b'), '../../../gallery/novo.widget.vue': load('n') },
    )
    expect(entries.map((e) => [e.id, e.name, e.unlisted])).toEqual([
      ['b', 'B', false],
      ['a', 'A', false],
      ['novo', 'novo', true],
    ])
    expect(entries[0]?.category).toBe('mac')
  })
})

describe('opções', () => {
  const options: LabOption[] = [
    { key: 'weather', type: 'toggle', label: 'Clima', default: false, group: 'Clima' },
    { key: 'effects', type: 'toggle', label: 'Efeitos', default: true, group: 'Clima', when: { weather: true } },
    { key: 'size', type: 'range', label: 'Altura', default: 90, group: 'Faixa' },
  ]

  it('usa os padrões e mantém só os valores salvos de chaves que ainda existem', () => {
    expect(initialValues(options, { size: 120, velha: 1 })).toEqual({ weather: false, effects: true, size: 120 })
    expect(initialValues(options, null)).toEqual({ weather: false, effects: true, size: 90 })
  })

  it('esconde a opção quando o `when` não bate', () => {
    expect(isVisible(options[1]!, { weather: false })).toBe(false)
    expect(isVisible(options[1]!, { weather: true })).toBe(true)
    expect(isVisible(options[0]!, {})).toBe(true)
  })

  it('agrupa na ordem em que o grupo aparece', () => {
    expect(groupOptions(options).map((g) => [g.group, g.options.length])).toEqual([['Clima', 2], ['Faixa', 1]])
  })
})

describe('compileEntry', () => {
  it('devolve a linha do erro quando o arquivo não compila', () => {
    const result = compileEntry('widget', '<widget>{ quebrado</widget>\n<template><div/></template>', 'x.widget.vue')
    expect(result.ok).toBe(false)
  })

  it('compila todos os papéis de parede e widgets da Galeria, com as opções normalizadas', async () => {
    expect(wallpaperEntries.length).toBeGreaterThan(0)
    expect(widgetEntries.length).toBeGreaterThan(0)
    for (const entry of [...wallpaperEntries, ...widgetEntries]) {
      const result = compileEntry(entry.kind, await entry.load(), entry.file)
      expect(result.ok, `${entry.file}: ${result.ok ? '' : result.message}`).toBe(true)
      if (result.ok) for (const opt of result.options) expect(opt.key).toBeTruthy()
    }
  })

  it('traduz `choice` dos widgets para `select` e mantém os grupos e o `when` dos papéis de parede', async () => {
    const sea = wallpaperEntries.find((e) => e.id === 'ceu-mar')!
    const result = compileEntry('wallpaper', await sea.load(), sea.file)
    if (!result.ok) throw new Error(result.message)
    const effects = result.options.find((o) => o.key === 'weatherEffects')
    expect(effects).toMatchObject({ type: 'toggle', group: 'Clima', when: { weather: true } })

    const withChoice = await (async () => {
      for (const entry of widgetEntries) {
        const r = compileEntry('widget', await entry.load(), entry.file)
        if (r.ok && r.kind === 'widget' && r.manifest.options.some((o) => o.type === 'choice')) return r
      }
      return null
    })()
    expect(withChoice?.options.some((o) => o.type === 'select')).toBe(true)
  })
})
