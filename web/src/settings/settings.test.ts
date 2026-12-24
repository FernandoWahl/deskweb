import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createApp, nextTick, type App } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { WallpaperOptionDef } from '../compiler/wallpaper-manifest'
import { setFormat } from '../i18n/format'
import { groupsOf, toggled } from './form'
import { FOOTER, GROUPS } from './panes'
import SettingsApp from './SettingsApp.vue'

const options: Record<string, WallpaperOptionDef> = {
  weather: { type: 'toggle', label: 'Clima ao vivo', group: 'Clima', default: false },
  clock: { type: 'toggle', label: 'Mostrar relógio', group: 'Exibição', default: true },
  city: { type: 'city', label: 'Cidade', group: 'Clima', when: { weather: true } },
}

describe('opções do papel de parede', () => {
  it('agrupa na ordem do manifesto e esconde o que depende de outra opção', () => {
    const names = (weather: boolean) => groupsOf(options, { weather }).map((g) => [g.name, g.fields.map((f) => f.key)])
    expect(names(false)).toEqual([['Clima', ['weather']], ['Exibição', ['clock']]])
    expect(names(true)).toEqual([['Clima', ['weather', 'city']], ['Exibição', ['clock']]])
  })

  it('marca e desmarca mantendo a ordem do manifesto', () => {
    const all = [{ value: 'cpu' }, { value: 'disk' }, { value: 'power' }]
    expect(toggled(all, ['power'], 'cpu')).toEqual(['cpu', 'power'])
    expect(toggled(all, ['cpu', 'power'], 'cpu')).toEqual(['power'])
  })
})

describe('janela de ajustes', () => {
  let app: App | undefined
  afterEach(() => {
    app?.unmount()
    document.body.replaceChildren()
    setFormat(null)
    vi.unstubAllGlobals()
  })

  const format = { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', temperatureUnit: 'celsius', windUnit: 'kmh', dateStyle: 'auto', firstWeekday: 1 }
  const settings = {
    enabled: true,
    page: {
      opacity: 1,
      wallpaperId: 'mar',
      wallpaperOptions: { weather: true, city: { city: 'Recife', lat: -8, lon: -35 } },
      formats: { language: 'system', date: 'auto', hour: 'system', temperature: 'celsius' },
      energy: { pauseWhenCovered: true, battery: 'low', pauseOnLowPower: true, pauseWhenHot: true, motion: 'full', batteryMotion: 'reduced' },
    },
    metrics: { interval: 2, groups: ['cpu', 'docker'] },
  }
  const wallpaper = (id: string, name: string, category: string) => ({ id, manifest: { name, category, description: `Sobre ${name}`, version: '1.0', capabilities: [], options } })
  const overview = {
    version: '0.1.0', settings, wallpaperId: 'mar', format, systemFormat: format, startsWithSystem: false,
    wallpapers: [wallpaper('mar', 'Céu · Mar', 'sky'), wallpaper('relogio', 'Relógio clássico', 'clock')],
  }
  const status = { enabled: true, reason: null, system: {} }

  async function open(answers: Record<string, (args: never) => unknown> = {}) {
    const all: Record<string, (args: never) => unknown> = {
      read_settings: () => overview,
      read_status: () => status,
      preview_format: () => format,
      save_settings: (args: { settings: unknown }) => ({ ...overview, settings: args.settings }),
      ...answers,
    }
    const invoke = vi.fn(async (command: string, args?: unknown) => all[command]!(args as never))
    vi.stubGlobal('__TAURI__', { core: { invoke } })
    const root = document.body.appendChild(document.createElement('div'))
    app = createApp(SettingsApp)
    app.mount(root)
    const button = (text: string) => [...root.querySelectorAll('button')].find((b) => b.textContent?.trim().endsWith(text))!
    await vi.waitFor(() => expect(button('Configurar…')).toBeDefined())
    const click = async (text: string) => {
      button(text).click()
      await nextTick()
    }
    const saved = () => invoke.mock.calls.filter(([c]) => c === 'save_settings').map(([, a]) => (a as { settings: typeof settings }).settings)
    return { root, button, click, saved }
  }

  it('tem o mesmo menu dos Ajustes do Mac', async () => {
    const swift = readFileSync(resolve(__dirname, '../../../Sources/DeskWeb/SettingsView.swift'), 'utf8')
    const title = (id: string) => new RegExp(`case \\.${id}: return String\\(localized: "([^"]+)"`).exec(swift)![1]
    const ids = (list: string) => list.split(',').map((id) => id.trim().slice(1))
    const groups = [...swift.matchAll(/case \.\w+: return \[(.+)\]/g)].map((m) => ids(m[1]!))
    const footer = ids(/static let footer: \[SettingsPane\] = \[(.+)\]/.exec(swift)![1]!)
    expect(GROUPS.map((g) => g.panes.map((p) => p.id))).toEqual(groups)
    expect(FOOTER.map((p) => p.id)).toEqual(footer)
    for (const p of [...GROUPS.flatMap((g) => g.panes), ...FOOTER]) expect(p.title).toBe(title(p.id))
  })

  it('só grava ao salvar, e reverter desfaz', async () => {
    const { button, click, saved } = await open()
    expect(button('Salvar').disabled).toBe(true)
    await click('Usar')
    expect(button('Salvar').disabled).toBe(false)
    await click('Reverter')
    expect(button('Salvar').disabled).toBe(true)
    expect(saved()).toEqual([])
    await click('Usar')
    await click('Salvar')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]!.page.wallpaperId).toBe('relogio')
    expect(saved()[0]!.metrics).toEqual(settings.metrics)
  })

  it('busca a cidade e guarda a escolhida', async () => {
    const { root, click, saved } = await open({ find_city: () => [{ label: 'Curitiba, Paraná, Brasil', name: 'Curitiba', latitude: -25.4, longitude: -49.3 }] })
    await click('Configurar…')
    const input = root.querySelector<HTMLInputElement>('form input[type=search]')!
    input.value = 'curitiba'
    input.dispatchEvent(new Event('input'))
    await nextTick()
    root.querySelector('form')!.dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(root.textContent).toContain('Curitiba, Paraná, Brasil'))
    await click('Curitiba, Paraná, Brasil')
    await click('Salvar')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]!.page.wallpaperOptions).toEqual({ weather: true, city: { city: 'Curitiba', lat: -25.4, lon: -49.3 } })
  })

  it('desligar um grupo mantém os que só o Mac tem', async () => {
    const { root, click, saved } = await open()
    await click('Monitoramento')
    root.querySelector<HTMLInputElement>('#group-cpu')!.click()
    await nextTick()
    await click('Salvar')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]!.metrics.groups).toEqual(['docker'])
  })

  it('avisa quando não grava, sem perder as mudanças', async () => {
    const { root, button, click } = await open({
      save_settings: () => {
        throw 'disco cheio'
      },
    })
    await click('Usar')
    await click('Salvar')
    await vi.waitFor(() => expect(root.querySelector('footer')?.textContent).toContain('disco cheio'))
    expect(button('Salvar').disabled).toBe(false)
  })

  it('abre todas as telas', async () => {
    const { root, click } = await open()
    for (const p of [...GROUPS.flatMap((g) => g.panes), ...FOOTER]) {
      await click(p.title)
      expect(root.querySelector('h1')!.textContent).toBe(p.title)
      expect(root.querySelector('.content')!.textContent!.includes('Ainda não disponível')).toBe(!p.ready)
    }
  })
})
