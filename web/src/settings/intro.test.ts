import { createApp, nextTick, type App } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import IntroApp from './IntroApp.vue'

describe('apresentação', () => {
  let app: App | undefined
  afterEach(() => {
    app?.unmount()
    document.body.innerHTML = ''
    vi.unstubAllGlobals()
  })

  async function open(answers: Record<string, (args: never) => unknown> = {}) {
    let settings = { page: { wallpaperId: 'mar' }, followsLocation: false }
    const view = () => ({
      settings: structuredClone(settings), editing: 'default', wallpaperId: settings.page.wallpaperId, startsWithSystem: false,
      shortcuts: { interactive: 'Ctrl+Alt+Win+I' }, format: { locale: 'pt-BR', language: 'pt' },
    })
    const manifest = (name: string) => ({ name, description: '', category: 'sky' })
    const all: Record<string, (args: never) => unknown> = {
      read_settings: view,
      save_settings: (args: { settings: typeof settings }) => ((settings = args.settings), view()),
      read_status: () => ({ location: { access: settings.followsLocation ? 'granted' : 'notAsked', place: null } }),
      start_with_system: () => true,
      read_backup: () => ({ available: {}, canUndo: false, file: '', phase: { kind: 'idle' } }),
      close_backup: () => ({ available: {}, canUndo: false, file: '', phase: { kind: 'idle' } }),
      read_wallpapers: () => ({ items: [
        { id: 'mar', use: 'mar', bundled: true, manifest: manifest('Mar') },
        { id: 'aurora', entry: { id: 'aurora', name: 'Aurora', status: {} } },
        { id: 'meu', file: 'meu.wallpaper.vue', error: 'quebrado' },
      ] }),
      read_themes: () => ({ builtIn: [{ key: 'foco', name: 'Foco', contents: [], blocks: [], unknown: [], preview: null }], received: [] }),
      install_wallpaper: () => undefined,
      close_window: () => undefined,
      ...answers,
    }
    const invoke = vi.fn(async (command: string, args?: unknown) => all[command]!(args as never))
    vi.stubGlobal('__TAURI__', { core: { invoke } })
    const root = document.body.appendChild(document.createElement('div'))
    app = createApp(IntroApp)
    app.mount(root)
    await vi.waitFor(() => expect(root.textContent).toContain('Bem-vindo ao DeskWeb'))
    const next = async () => {
      await vi.waitFor(() => expect(root.querySelector<HTMLButtonElement>('button[type=submit]')!.disabled).toBe(false))
      root.querySelector('form')!.dispatchEvent(new Event('submit', { cancelable: true }))
      await nextTick()
    }
    const click = async (text: string) => {
      const button = [...root.querySelectorAll('button')].find((b) => b.textContent!.trim() === text)
      expect(button, text).toBeDefined()
      button!.click()
      await nextTick()
    }
    return { root, invoke, next, click, settings: () => settings }
  }

  it('passa pelas cinco etapas e só liga o que a pessoa permite', async () => {
    const { root, next, click, invoke, settings } = await open()
    const titles = []
    for (let i = 0; i < 3; i++) {
      await next()
      titles.push(root.querySelector('h1')!.textContent)
    }
    expect(titles).toEqual(['O que ele faz', 'Modo interação', 'Permissões'])
    expect(settings().followsLocation).toBe(false)
    expect(invoke).not.toHaveBeenCalledWith('start_with_system', expect.anything())
    await click('Permitir todas')
    await vi.waitFor(() => expect(root.querySelectorAll('.granted')).toHaveLength(2), { timeout: 3000 })
    expect(settings().followsLocation).toBe(true)
    await next()
    expect(root.querySelector('h1')!.textContent).toBe('Tudo pronto')
    await next()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(invoke).not.toHaveBeenCalledWith('install_wallpaper', expect.anything())
  })

  it('baixa a cena escolhida antes de usar, e continua aberta se não der', async () => {
    let fails = true
    const { root, next, click, invoke, settings } = await open({
      install_wallpaper: () => {
        if (fails) throw 'sem internet'
      },
    })
    await click('Pular apresentação')
    expect([...root.querySelectorAll('.scenes button')].map((b) => b.textContent!.trim().slice(-6))).toEqual([expect.stringContaining('Mar'), 'Aurora'])
    root.querySelectorAll<HTMLButtonElement>('.scenes button')[1]!.click()
    await next()
    await vi.waitFor(() => expect(root.textContent).toContain('Não foi possível instalar Aurora: sem internet'))
    expect(settings().page.wallpaperId).toBe('mar')
    fails = false
    await next()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(settings().page.wallpaperId).toBe('aurora')
  })

  // Temas escondidos até serem refeitos (HIDDEN em panes.ts).
  it.skip('começa por um tema pronto, e avisa o que não deu para baixar', async () => {
    const { root, next, click, invoke } = await open({ use_theme: () => ({ missing: ['pomodoro'], previous: null }) })
    await click('Pular apresentação')
    root.querySelector<HTMLButtonElement>('.scenes button')!.click()
    await next()
    await vi.waitFor(() => expect(root.textContent).toContain('nem na Galeria: pomodoro.'))
    expect(invoke).toHaveBeenCalledWith('use_theme', { key: 'foco', accepted: [] })
    expect(invoke).not.toHaveBeenCalledWith('close_window', undefined)
    await next()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(invoke.mock.calls.filter(([command]) => command === 'use_theme')).toHaveLength(1)
  })

  it('restaura um backup com senha e fica com a cena dele', async () => {
    const view = (phase: object) => ({ available: {}, canUndo: false, file: 'mesa.deskwebbackup', phase })
    const { root, next, click, invoke } = await open({
      choose_backup: () => view({ kind: 'password', wrong: false }),
      unlock_backup: ({ password }: { password: string }) =>
        password === 'certa123' ? view({ kind: 'choose', sections: { profiles: 2, widgets: 0 }, createdAt: '2026-12-01T10:00:00Z', appVersion: '0.32.2' }) : view({ kind: 'password', wrong: true }),
      restore_backup: () => view({ kind: 'done' }),
    })
    const type = async (text: string) => {
      const input = root.querySelector<HTMLInputElement>('input[type=password]')!
      input.value = text
      input.dispatchEvent(new Event('input'))
      await nextTick()
      await next()
    }
    await click('Pular apresentação')
    await click('Restaurar…')
    await vi.waitFor(() => expect(root.textContent).toContain('mesa.deskwebbackup'))
    await type('errada12')
    await vi.waitFor(() => expect(root.textContent).toContain('Senha incorreta'))
    await type('certa123')
    await vi.waitFor(() => expect(root.textContent).toContain('O que trazer?'))
    await next()
    await vi.waitFor(() => expect(root.textContent).toContain('Sua mesa está de volta'))
    expect(invoke).toHaveBeenCalledWith('restore_backup', { sections: ['profiles'], records: {} })
    await next()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(invoke).not.toHaveBeenCalledWith('save_settings', expect.anything())
  })
})
