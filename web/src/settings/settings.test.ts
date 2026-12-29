import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createApp, nextTick, type App } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { ScenesView } from './scenes'
import type { WallpaperOptionDef } from '../compiler/wallpaper-manifest'
import { setFormat } from '../i18n/format'
import { TABLES } from '../i18n/messages'
import { groupsOf, toggled } from './form'
import { WALLPAPER_GUIDE, WIDGET_GUIDE } from './guides'
import { FOOTER, GROUPS, HIDDEN } from './panes'
import { SECTIONS } from './params'
import { parseNotes } from './notes'
import SettingsApp from './SettingsApp.vue'
import type { GalleryView } from './gallery'
import { fitsSegmented, isMissing, matches, sections, type WidgetsView } from './widgets'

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

describe('widgets', () => {
  const option = (key: string, group?: string) => ({ key, group, type: 'text' as const, label: key, default: '' })

  it('separa as opções por seção, na ordem em que aparecem', () => {
    const list = sections([option('a', 'Conta'), option('b'), option('c', 'Conta')])
    expect(list.map((s) => [s.title, s.options.map((o) => o.key)])).toEqual([['Conta', ['a', 'c']], [undefined, ['b']]])
  })

  it('cobra o campo obrigatório vazio', () => {
    expect(isMissing({ ...option('a'), required: true }, '  ')).toBe(true)
    expect(isMissing({ ...option('a'), required: true }, 'x')).toBe(false)
    expect(isMissing(option('a'), '')).toBe(false)
  })

  it('usa botões só para poucas escolhas curtas', () => {
    expect(fitsSegmented([{ label: 'Dia' }, { label: 'Semana' }])).toBe(true)
    expect(fitsSegmented([{ label: 'Uma escolha comprida demais' }, { label: 'Outra comprida' }])).toBe(false)
  })

  it('busca por palavras, sem ligar para acento', () => {
    expect(matches('memoria uso', 'Uso de Memória')).toBe(true)
    expect(matches('disco', 'Uso de Memória')).toBe(false)
    expect(matches('', 'Qualquer')).toBe(true)
  })
})

describe('notas da versão', () => {
  it('lê títulos, itens, negrito e links', () => {
    const blocks = parseNotes('## Novidades\n\n- **Backup**: salva [tudo](https://x.y)\nTexto\n#\n')
    expect(blocks.map((b) => [b.kind, b.parts.map((p) => p.text).join('')])).toEqual([
      ['heading', 'Novidades'],
      ['bullet', 'Backup: salva tudo'],
      ['text', 'Texto'],
    ])
    expect(blocks[1]!.parts[0]).toEqual({ text: 'Backup', bold: true })
  })
})

describe('documentação', () => {
  const read = (path: string) => readFileSync(resolve(__dirname, '../../..', path), 'utf8')
  const params = SECTIONS.flatMap((s) => s.params)
  const guides = [WIDGET_GUIDE, WALLPAPER_GUIDE]
  const texts = (guide: (typeof guides)[number]) => [
    guide.intro,
    guide.link.label,
    ...guide.sections.flatMap((s) => [
      s.title,
      ...s.blocks.flatMap((b) => ('text' in b ? [b.text] : 'steps' in b ? b.steps : 'bullets' in b ? b.bullets : 'fields' in b ? b.fields.map((f) => f[1]) : [])),
    ]),
  ]

  it('lista parâmetros do Mac, na mesma ordem', () => {
    const swift = read('Sources/DeskWebCore/ParamCatalog.swift').split('sections: [ParamSection]')[1]!
    const paths = [...swift.matchAll(/(?:\bp\(|base\(|jsPath: )\s*"([^"]+)"/g)].map((m) => m[1])
    const listed = params.map((p) => p.path)
    expect(listed).toEqual(paths.filter((path) => listed.includes(path!)))
  })

  it('mostra no endereço exatamente o que o Windows envia', () => {
    const sent = Object.keys(JSON.parse(read('contract/fixtures/url-windows.json')))
    // Dependem do computador (bateria e rede) e faltam no exemplo.
    const optional = ['deskweb_power_percent', 'deskweb_power_time_remaining', 'deskweb_network_local_ip']
    const promised = params.filter((p) => p.url).map((p) => p.url!)
    expect(promised.filter((url) => !optional.includes(url)).sort()).toEqual(sent.filter((url) => url !== 'deskweb_reduced_motion').sort())
  })

  it('usa os textos dos guias do Mac, todos traduzidos', () => {
    const swift = ['WidgetGuidePane', 'WallpaperGuidePane'].map((f) => read(`Sources/DeskWeb/${f}.swift`)).join('').replaceAll('\\"', '"')
    for (const text of guides.flatMap(texts)) expect(swift).toContain(text.split('%@')[0])
    const all = [...guides.flatMap((g) => [...texts(g), g.notice]), ...SECTIONS.map((s) => s.title), ...params.map((p) => p.detail)]
    for (const language of ['en', 'es']) expect(all.filter((text) => !(text in TABLES[language]!))).toEqual([])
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
      widgetOpacity: 1,
      wallpaperId: 'mar',
      wallpaperOptions: { weather: true, city: { city: 'Recife', lat: -8, lon: -35 } },
      formats: { language: 'system', date: 'auto', hour: 'system', temperature: 'celsius' },
      energy: { pauseWhenCovered: true, battery: 'low', pauseOnLowPower: true, pauseWhenHot: true, motion: 'full', batteryMotion: 'reduced' },
      lockScreen: { enabled: false, interval: 5, refreshOnLock: true },
    },
    metrics: { interval: 2, groups: ['cpu', 'docker'], nowPlaying: false, calendar: false },
    defaultURL: null as string | null,
    urls: { antiga: 'site.com' } as Record<string, string>,
    screens: { dell: 'DELL P2419H', antiga: 'LG' } as Record<string, string>,
    contents: {}, screenProfiles: {} as Record<string, string>, screenAliases: {} as Record<string, string>,
    followsLocation: false,
  }
  const wallpaper = (id: string, name: string, category: string) => ({ id, manifest: { name, category, description: `Sobre ${name}`, version: '1.0', capabilities: [], options } })
  const profile = (id: string, name: string) => ({ id, name, symbol: 'star', color: 'gray', urls: {}, page: {}, widgets: {}, meeting: { action: 'none', calendars: [] } })
  const profiles = {
    profiles: [profile('default', 'Padrão'), profile('p2', 'Trabalho')], active: 'default',
    schedule: { enabled: false, wifiRules: [], rules: [], fallbackProfile: 'default' }, overlaps: [], reason: { kind: 'manual' }, chosen: false, calendars: [] as string[], wifi: { name: 'Casa' },
  }
  const overview = {
    version: '0.1.0', settings, editing: 'default', profiles, wallpaperId: 'mar', format, systemFormat: format, startsWithSystem: false,
    interactionPinned: false, shortcuts: { interactive: 'Ctrl+Alt+Win+I', settings: 'Ctrl+Alt+Win+A' },
    wallpapers: [wallpaper('mar', 'Céu · Mar', 'sky'), wallpaper('relogio', 'Relógio clássico', 'clock')],
    connected: [{ id: 'dell', name: 'DELL P2419H', index: 1, frame: { x: 0, y: 0, width: 1920, height: 1080 } }],
  }
  const sceneEntry = { id: 'novo', name: 'Aurora', description: 'Luzes', category: 'sky', version: '1.1', file: 'novo.wallpaper.vue', network: false, interactive: false, capabilities: [], lockScreen: true, changes: 'Mais verde', author: null, github: null, preview: null, status: { installed: false, update: false, edited: false, version: null }, local: null, busy: false }
  const scenes = {
    items: [...overview.wallpapers.map((w) => ({ ...w, use: w.id, bundled: true })), { id: 'novo', entry: sceneEntry }],
    loading: false, fetched: Date.now(), error: null, automatic: true,
  } as unknown as ScenesView
  const status = { enabled: true, reason: null, system: {} }
  const manifest = {
    name: 'Nota', description: 'Texto livre', icon: 'note', size: { default: { w: 2, h: 2 }, min: { w: 1, h: 1 }, max: { w: 4, h: 4 } }, network: false,
    options: [{ key: 'texto', type: 'text', label: 'Texto', default: '', required: true }],
  }
  const widgets = {
    loaded: true, desktopIcons: true, editing: false, enabled: true,
    library: [{ id: 'user:nota', file: 'nota.widget.vue', title: 'Nota', screens: 1, manifest }],
    screens: [{
      screen: { id: 'dell', name: 'DELL P2419H', index: 1 }, layer: { iconColumns: 1, iconRows: null }, blocked: null,
      grid: { columns: 12, rows: 6, cell: 100, reserved: { x: 11, y: 0, w: 1, h: 6 } },
      items: [{ id: 'i1', widget: 'user:nota', x: 0, y: 1, w: 2, h: 2 }, { id: 'i2', widget: 'user:sumiu', x: 3, y: 0, w: 1, h: 1 }],
    }],
  } as unknown as WidgetsView

  const gallery = {
    items: [
      { id: 'hora', name: 'Hora', description: 'Relógio', category: 'time', version: '2.0', file: 'hora.widget.vue', size: [2, 1], network: false, changes: 'Mais bonito', author: null, github: 'FernandoWahl', preview: null, status: { installed: true, update: true, edited: true, version: '1.0' }, local: 'hora.widget.vue', busy: false },
      { id: 'cpu', name: 'CPU', description: 'Uso', category: 'mac', version: '1.0', file: 'cpu.widget.vue', size: [2, 1], network: true, changes: null, author: null, github: null, preview: null, status: { installed: false, update: false, edited: false, version: null }, local: null, busy: false },
    ],
    library: [{ ...widgets.library[0]!, id: 'user:hora', file: 'hora.widget.vue', title: 'Hora' }, widgets.library[0]!],
    loading: false, bulk: null, import: null, fetched: Date.now(), error: null, folder: 'C:\\widgets',
  } as GalleryView

  async function open(answers: Record<string, (args: never) => unknown> = {}) {
    const all: Record<string, (args: never) => unknown> = {
      read_settings: () => overview,
      read_status: () => status,
      read_updates: () => ({ automatic: true, state: 'available', detail: '0.40.0' }),
      preview_format: () => format,
      open_release: () => undefined,
      check_url: (args: { text: string }) => !args.text.includes(' '),
      reload_screen: () => undefined,
      identify_screens: () => undefined,
      read_widgets: () => widgets,
      read_gallery: () => gallery,
      read_wallpapers: () => scenes,
      read_accounts: () => [],
      read_calendars: () => [],
      read_lock_screen: () => ({ updated: null, working: false, error: null }),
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
    return { root, button, click, saved, invoke }
  }

  it('atualiza com um clique e mostra por que não deu', async () => {
    const { root, click, invoke } = await open({ install_update: () => Promise.reject('A assinatura não confere') })
    await click('Geral e Sobre')
    await vi.waitFor(() => expect(root.textContent).toContain('Versão 0.40.0 disponível.'))
    await click('Atualizar agora')
    await vi.waitFor(() => expect(root.textContent).toContain('Não foi possível atualizar: A assinatura não confere'))
    expect(invoke).toHaveBeenCalledWith('install_update', undefined)
    await click('Abrir página do release')
    expect(invoke).toHaveBeenCalledWith('open_release', undefined)
  })

  it('tem o mesmo menu dos Ajustes do Mac', async () => {
    const swift = readFileSync(resolve(__dirname, '../../../Sources/DeskWeb/SettingsView.swift'), 'utf8')
    const title = (id: string) => new RegExp(`case \\.${id}: return (?:String\\(localized: )?"([^"]+)"`).exec(swift)![1]
    const ids = (list: string) => list.split(',').map((id) => id.trim().slice(1))
    const groups = [...swift.matchAll(/case \.\w+: return \[(.+)\]/g)].map((m) => ids(m[1]!))
    const footer = ids(/static let footer: \[SettingsPane\] = \[(.+)\]/.exec(swift)![1]!)
    expect(GROUPS.map((g) => g.panes.map((p) => p.id))).toEqual(groups)
    expect(FOOTER.map((p) => p.id)).toEqual(footer)
    expect(HIDDEN.map((p) => p.id)).toEqual(ids(/static let hidden: \[SettingsPane\] = \[(.+)\]/.exec(swift)![1]!))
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

  it('mostra os widgets da tela, edita as opções e põe outro', async () => {
    const view = { manifest, chosen: { texto: '' }, defaults: { texto: '' }, accounts: [], size: { w: 2, h: 2 } }
    const { root, button, click, invoke } = await open({
      read_widget_options: () => view, set_widget_options: () => undefined, add_widget: () => [null, widgets],
    })
    await click('Widgets')
    await vi.waitFor(() => expect(root.textContent).toContain('2 × 2 quadros · coluna 1, linha 2'))
    expect(root.textContent).toContain('Arquivo não encontrado')

    await click('Opções…')
    await vi.waitFor(() => expect(root.textContent).toContain('Preencha Texto'))
    const field = root.querySelector<HTMLInputElement>('dialog input')!
    field.value = 'Oi'
    field.dispatchEvent(new Event('input'))
    await nextTick()
    root.querySelector<HTMLButtonElement>('dialog button[type=submit]')!.click()
    await vi.waitFor(() => expect(root.querySelector('dialog')).toBeNull())
    expect(invoke).toHaveBeenCalledWith('set_widget_options', { instance: 'i1', screen: 'dell', profile: 'default', options: { texto: 'Oi' } })

    const add = root.querySelector<HTMLSelectElement>('select[aria-label="Adicionar widget"]')!
    add.value = 'user:nota'
    add.dispatchEvent(new Event('change'))
    await vi.waitFor(() => expect(root.textContent).toContain('Não há espaço livre para Nota'))
    expect(button('Salvar').disabled).toBe(true)
  })

  it('instala, resolve o conflito da atualização e cria um widget na galeria', async () => {
    const { root, button, click, invoke } = await open({
      install_widget: () => undefined,
      read_widget_templates: () => [{ id: 'contador-de-dias', manifest }],
      plan_widget_file: () => 'viagem.widget.vue',
      create_widget: () => 'viagem.widget.vue',
    })
    await click('Galeria de widgets')
    await vi.waitFor(() => expect(button('Instalar')).toBeDefined())
    const cards = () => [...root.querySelectorAll('.grid li strong')].map((e) => e.textContent)
    expect(cards()).toEqual(['Nota', 'Hora', 'CPU'])
    await click('Instalar')
    await vi.waitFor(() => expect(root.textContent).toContain('CPU instalado.'))
    expect(invoke).toHaveBeenCalledWith('install_widget', { id: 'cpu', keepCopy: false })

    await click('Seus 1')
    expect(cards()).toEqual(['Nota'])
    await click('Com atualização 1')
    await click('Atualizar')
    await click('Guardar a minha como cópia e atualizar')
    await vi.waitFor(() => expect(root.textContent).toContain('Hora atualizado para a versão 2.0.'))
    expect(invoke).toHaveBeenCalledWith('install_widget', { id: 'hora', keepCopy: true })

    root.querySelector<HTMLElement>('.grid .open')!.click()
    await nextTick()
    expect(root.textContent).toContain('2.0 · você tem a 1.0')
    expect(root.textContent).toContain('hora.widget.vue · você mudou depois de instalar')
    expect(root.textContent).toContain('Novo na 2.0: Mais bonito')

    root.querySelector<HTMLElement>('.back')!.click()
    await nextTick()
    await click('Novo widget…')
    await vi.waitFor(() => expect(root.textContent).toContain('viagem.widget.vue'))
    await click('Criar')
    await vi.waitFor(() => expect(root.textContent).toContain('Criado viagem.widget.vue.'))
  })

  it('cadastra, testa e remove uma conta', async () => {
    const row = { id: 'c1', service: 'ntfy', name: 'Avisos', url: 'https://ntfy.sh', key: '••••1234', topics: ['a'], uses: 2, feed: { state: 'failed', message: 'O servidor respondeu 500' } }
    const { root, button, click, invoke } = await open({
      read_accounts: () => [row],
      read_account: () => ({ ...row, key: 'tk_1234', topics: 'a' }),
      test_account: () => 'ana',
      save_account: () => undefined,
      remove_account: () => undefined,
    })
    await click('Contas')
    await vi.waitFor(() => expect(root.textContent).toContain('O servidor respondeu 500'))
    await click('Testar')
    await vi.waitFor(() => expect(root.textContent).toContain('Conectado como ana'))

    const add = root.querySelector<HTMLSelectElement>('.heading select')!
    add.value = 'kanbanize'
    add.dispatchEvent(new Event('change'))
    await nextTick()
    const form = root.querySelector('form')!
    expect(form.textContent).not.toContain('Tópicos')
    const save = () => root.querySelector<HTMLButtonElement>('dialog .primary')!
    expect(save().disabled).toBe(true)
    const [name, url] = [...form.querySelectorAll('input')]
    url!.value = 'https://empresa.kanbanize.com'
    url!.dispatchEvent(new Event('input'))
    await nextTick()
    expect(name!.placeholder).toBe('Kanbanize · empresa.kanbanize.com')
    form.dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(root.querySelector('form')).toBeNull())
    expect(invoke).toHaveBeenCalledWith('save_account', { account: expect.objectContaining({ id: '', service: 'kanbanize', url: 'https://empresa.kanbanize.com' }) })

    root.querySelector<HTMLElement>('li .plain')!.click()
    await nextTick()
    expect(root.textContent).toContain('Usada por 2 widgets.')
    root.querySelector<HTMLElement>('dialog .danger')!.click()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('remove_account', { id: 'c1' }))
    expect(button('Remover')).toBeUndefined()
  })

  it('lê um calendário por endereço e já liga a agenda', async () => {
    const source = { id: '1', name: 'Casa', url: 'https://a.com/b.ics', color: '#0a78d6' }
    let rows: unknown[] = []
    const { root, button, click, invoke } = await open({
      read_calendars: () => rows,
      save_calendar: ({ calendar }: { calendar: { url: string } }) => {
        if (calendar.url.endsWith('/x')) throw 'Este endereço não é de um calendário (.ics)'
        rows = [{ source, events: 3, problem: null }]
      },
      remove_calendar: () => (rows = []),
    })
    await click('Monitoramento')
    await click('Adicionar calendário…')
    const form = root.querySelector('form')!
    const type = async (url: string) => {
      const field = form.querySelector('input')!
      field.value = url
      field.dispatchEvent(new Event('input'))
      await nextTick()
    }
    const save = root.querySelector<HTMLButtonElement>('dialog .primary')!
    expect(save.disabled).toBe(true)
    await type('https://a.com/x')
    form.dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(root.textContent).toContain('Este endereço não é de um calendário'))
    await type('webcal://a.com/b.ics')
    form.dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(root.textContent).toContain('agora: 3 eventos nos próximos 7 dias'))
    expect(root.querySelector<HTMLInputElement>('#calendar')!.checked).toBe(true)
    expect(button('Salvar').disabled).toBe(false)

    root.querySelector<HTMLElement>('.plain')!.click()
    await nextTick()
    root.querySelector<HTMLElement>('dialog .danger')!.click()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('remove_calendar', { id: '1' }))
  })

  it('escolhe o que muda numa reunião, com quais calendários', async () => {
    let view = { ...profiles, calendars: ['Trabalho', 'Casa'] }
    const { root, button, click, invoke } = await open({
      read_settings: () => ({ ...overview, profiles: view }),
      read_profiles: () => view,
      update_profile: ({ meeting }: { meeting: (typeof profiles.profiles)[0]['meeting'] }) =>
        (view = { ...view, profiles: view.profiles.map((p) => (p.id === 'default' ? { ...p, meeting } : p)) }),
    })
    await click('Perfis')
    await vi.waitFor(() => expect(root.querySelector('#meeting')).toBeTruthy())
    const select = root.querySelector<HTMLSelectElement>('#meeting')!
    select.value = 'switchProfile'
    select.dispatchEvent(new Event('change'))
    await vi.waitFor(() => expect(button('Todos')).toBeDefined())
    expect(button('Todos').getAttribute('aria-pressed')).toBe('true')
    await click('Casa')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('update_profile', { id: 'default', meeting: { action: 'switchProfile', targetProfile: 'p2', calendars: ['Casa'] } }))
  })

  it('mantém o modo interação ligado na hora, sem Salvar', async () => {
    let refuse = false
    const { root, button, click, invoke } = await open({
      pin_interaction: (args: { on: boolean }) => {
        if (refuse) throw new Error('disco cheio')
        return args.on
      },
    })
    await click('Geral e Sobre')
    const input = root.querySelector<HTMLInputElement>('#pinned')!
    input.click()
    await vi.waitFor(() => expect(root.textContent).toContain('também depois de reabrir o app'))
    expect(invoke).toHaveBeenCalledWith('pin_interaction', { on: true })
    expect(button('Salvar')?.disabled ?? true).toBe(true)
    expect(root.textContent).toContain('Ctrl+Alt+Win+I')
    expect(root.textContent).toContain('Versão 0.40.0 disponível.')
    refuse = true
    input.click()
    await vi.waitFor(() => expect(root.textContent).toContain('disco cheio'))
    expect(input.checked).toBe(true)
  })

  it('backup automático: só liga com pasta, e horário e quantidade vão juntos', async () => {
    let auto = { enabled: false, folder: '', time: 720, keep: 2, last: null as number | null, error: null as string | null }
    const view = () => ({ available: {}, auto: { ...auto }, canUndo: false, file: '', phase: { kind: 'idle' } })
    const { root, click, invoke } = await open({
      read_backup: view,
      choose_auto_folder: () => ((auto = { ...auto, folder: 'D:\\Copias' }), view()),
      save_auto_backup: (a) => ((auto = { ...auto, ...(a as object), last: 1_798_000_000 }), view()),
    })
    const field = (type: string) => root.querySelector<HTMLInputElement>(`.card input[type=${type}]`)!
    const type = (kind: string, text: string) => {
      field(kind).value = text
      field(kind).dispatchEvent(new Event('change'))
    }
    await click('Backup')
    await vi.waitFor(() => expect(root.textContent).toContain('Automático'))
    await click('Automático')
    expect(field('checkbox').disabled).toBe(true)
    await click('Escolher…')
    await vi.waitFor(() => expect(root.textContent).toContain('D:\\Copias'))
    field('checkbox').dispatchEvent(new Event('change'))
    await vi.waitFor(() => expect(root.textContent).toContain('Último backup'))
    expect(invoke).toHaveBeenLastCalledWith('save_auto_backup', { enabled: true, time: 720, keep: 2 })
    type('time', '19:30')
    await vi.waitFor(() => expect(invoke).toHaveBeenLastCalledWith('save_auto_backup', { enabled: true, time: 1170, keep: 2 }))
    await vi.waitFor(() => expect(root.textContent).not.toContain('Aguarde'))
    type('number', '99')
    expect(field('number').value).toBe('2')
    type('number', '5')
    await vi.waitFor(() => expect(invoke).toHaveBeenLastCalledWith('save_auto_backup', { enabled: true, time: 1170, keep: 5 }))
  })

  it('cria um backup e restaura outro com senha', async () => {
    const agua = { 'deskweb.registros.agua': '1' }
    localStorage.setItem('deskweb.registros.agua', '1')
    const available = { profiles: 2, wallpapers: 0, widgets: 0, settings: null, accounts: 1 }
    const auto = { enabled: false, folder: '', time: 720, keep: 2, last: null, error: null }
    const at = (phase: object) => ({ available, auto, canUndo: true, file: 'casa.deskwebbackup', phase })
    const { root, button, click, invoke } = await open({
      read_backup: () => at({ kind: 'idle' }),
      create_backup: () => 'C:\\Users\\ana\\DeskWeb.deskwebbackup',
      choose_backup: () => at({ kind: 'password', wrong: false }),
      unlock_backup: (a) => at((a as { password: string }).password === 'certa' ? { kind: 'choose', sections: { profiles: 1, widgets: 0, settings: null }, createdAt: '2026-12-23T15:00:00Z', appVersion: '0.32.2' } : { kind: 'password', wrong: true }),
      restore_backup: () => ({ ...at({ kind: 'done' }), records: { 'deskweb.registros.cafe': '2' } }),
    })
    const type = (field: Element, text: string) => {
      ;(field as HTMLInputElement).value = text
      field.dispatchEvent(new Event('input'))
      return nextTick()
    }
    const checked = () => [...root.querySelectorAll<HTMLInputElement>('input[type=checkbox]:checked')].map((i) => i.value)
    await click('Backup')
    await vi.waitFor(() => expect(checked()).toEqual(['profiles', 'records', 'settings', 'accounts']))
    // Com as contas, a senha é obrigatória.
    expect(button('Criar backup…')!.disabled).toBe(true)
    const [password, again] = root.querySelectorAll('input[type=password]')
    await type(password!, 'senha comprida')
    expect(root.textContent).toContain('As senhas não são iguais.')
    await type(again!, 'senha comprida')
    root.querySelector('form')!.dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(root.textContent).toContain('DeskWeb.deskwebbackup'))
    expect(invoke).toHaveBeenCalledWith('create_backup', { sections: ['profiles', 'settings', 'accounts', 'records'], password: 'senha comprida', records: agua })

    await click('Restaurar')
    await click('Escolher arquivo…')
    for (const [typed, expected] of [['errada', 'Senha incorreta'], ['certa', 'O que restaurar']] as const) {
      await vi.waitFor(() => expect(root.querySelector('form input')).toBeTruthy())
      await type(root.querySelector('form input')!, typed)
      root.querySelector('form')!.dispatchEvent(new Event('submit'))
      await vi.waitFor(() => expect(root.textContent).toContain(expected))
    }
    expect(root.textContent).toContain('Criado em 23 de dezembro de 2026, no DeskWeb 0.32.2')
    expect(checked()).toEqual(['profiles', 'settings'])
    root.querySelector<HTMLButtonElement>('.actions .primary')!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Tudo de volta'))
    expect(invoke).toHaveBeenCalledWith('restore_backup', { sections: ['profiles', 'settings'], records: agua })
    expect({ ...localStorage }).toEqual({ 'deskweb.registros.cafe': '2' })
    localStorage.clear()
  })

  it('edita, ativa, cria e agenda perfis', async () => {
    let view = profiles as typeof profiles & Record<string, unknown>
    const { root, click, invoke } = await open({
      read_settings: ({ profile: id }: { profile?: string }) => ({ ...overview, editing: id ?? view.active, profiles: view }),
      activate_profile: ({ id }: { id: string }) => (view = { ...view, active: id }),
      create_profile: ({ name }: { name: string }) => ['p3', (view = { ...view, profiles: [...view.profiles, profile('p3', name)] })],
      save_schedule: ({ schedule }: { schedule: typeof profiles.schedule }) => (view = { ...view, schedule }),
      read_profiles: () => view,
    })
    await click('Perfis')
    root.querySelectorAll<HTMLButtonElement>('.pick')[1]!.click()
    await nextTick()
    root.querySelector<HTMLButtonElement>('[data-edit=screens]')!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Trabalho, que não está ativo'))
    expect(root.querySelector('h1')!.textContent).toBe('Telas')

    await click('Perfis')
    root.querySelector<HTMLButtonElement>('[data-activate=p2]')!.click()
    await vi.waitFor(() => expect(root.querySelector('[data-activate=default]')).toBeTruthy())

    await click('Novo perfil…')
    const name = root.querySelector<HTMLInputElement>('#new-name')!
    name.value = 'Foco'
    name.dispatchEvent(new Event('input'))
    await nextTick()
    root.querySelector<HTMLFormElement>('#new-profile')!.requestSubmit()
    await vi.waitFor(() => expect(root.querySelectorAll('.pick')).toHaveLength(3))
    expect(invoke).toHaveBeenCalledWith('create_profile', { name: 'Foco', symbol: 'briefcase', color: 'blue', source: 'p2', activate: true })

    root.querySelector<HTMLInputElement>('#rules-on')!.click()
    await vi.waitFor(() => expect(root.querySelector('[data-add=wifi]')).toBeTruthy())
    root.querySelector<HTMLButtonElement>('[data-add=wifi]')!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Conectado agora: Casa'))
    root.querySelector<HTMLButtonElement>('[data-add=time]')!.click()
    await vi.waitFor(() => expect(view.schedule.rules).toMatchObject([{ profileID: 'p2', start: 540, end: 1080 }]))
    await vi.waitFor(() => expect(root.querySelectorAll('.days [aria-pressed=true]')).toHaveLength(5))
  })

  it('liga a conexão dos agentes e instala os avisos', async () => {
    const view = {
      settings: { enabled: false, port: 47823, token: 'dw_0123456789abcdef', forgetAfterMinutes: 30, allowCards: true, allowWidgets: true, allowScreens: false, projects: [] },
      status: { running: false },
      hooks: { claude: 'off', codex: 'off', cursor: 'off', agy: 'off', gemini: 'off', copilot: 'off', opencode: 'off' },
      sessions: [{ id: 'claude:1', source: 'claude', project: 'loja', state: 'waiting', detail: 'Permissão', since: 1, updated: 1 }],
      cards: [],
    }
    const saved: unknown[] = []
    const { root, click } = await open({
      read_agents: () => view,
      save_agents: ({ settings }: { settings: typeof view.settings }) => {
        saved.push(settings)
        return { ...view, settings, status: { running: true } }
      },
      set_agent_hooks: () => Promise.reject('arquivo quebrado'),
    })
    await click('Agentes')
    await vi.waitFor(() => expect(root.querySelector('#agents-on')).toBeTruthy())
    expect(root.textContent).not.toContain('De onde vêm as sessões')
    root.querySelector<HTMLInputElement>('#agents-on')!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Ouvindo na porta 47823'))
    expect(saved).toMatchObject([{ enabled: true, port: 47823 }])
    await click('Detalhes')
    expect(root.textContent).toContain('dw_••••••••••••cdef')
    expect(root.textContent).toContain('Permissão')
    root.querySelector<HTMLButtonElement>('[data-install=claude]')!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Não deu certo: arquivo quebrado'))
  })

  it('mostra o que está tocando depois de ligado', async () => {
    const { root, click } = await open({
      read_status: () => ({
        enabled: true,
        reason: null,
        system: {},
        nowPlaying: { latest: { title: 'Aquarela', artist: 'Toquinho', app: { name: 'Spotify' }, kind: 'music', playing: true, rate: 1 } },
      }),
    })
    await click('Monitoramento')
    expect(root.textContent).not.toContain('Aquarela')
    root.querySelector<HTMLInputElement>('#now-playing')!.click()
    await nextTick()
    expect(root.textContent).toContain('Clique em Salvar para começar.')
    await click('Salvar')
    await vi.waitFor(() => expect(root.textContent).toContain('agora: Aquarela — Toquinho · Spotify (tocando)'))
  })

  it('segue a localização do computador no lugar da cidade escolhida', async () => {
    const status = { enabled: true, reason: null, system: {}, nowPlaying: { latest: null } }
    const { root, saved, click } = await open({
      read_status: () => ({ ...status, location: { access: 'denied', place: null } }),
    })
    await click('Configurar…')
    expect(root.textContent).toContain('Desligado, vale a cidade escolhida na busca.')
    expect(root.querySelector('.city')).not.toBeNull()
    root.querySelector<HTMLInputElement>('#follow-location')!.click()
    await nextTick()
    expect(root.querySelector('.city')).toBeNull()
    await vi.waitFor(() => expect(root.textContent).toContain('O Windows negou a Localização ao DeskWeb.'))
    await click('Salvar')
    await vi.waitFor(() => expect(saved()[0]!.followsLocation).toBe(true))
  })

  it('liga a foto da tela de bloqueio só com um papel de parede que serve', async () => {
    const { root, click, saved } = await open()
    await click('Tela de bloqueio')
    expect(root.textContent).toContain('Desligado')
    root.querySelector<HTMLInputElement>('#lock-on')!.click()
    await nextTick()
    expect(root.textContent).toContain('Céu · Mar não serve para a tela de bloqueio')
    await click('15 min')
    await click('Salvar')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]!.page.lockScreen).toEqual({ enabled: true, interval: 15, refreshOnLock: true })
  })

  it('baixa um papel de parede e pergunta antes de trocar um arquivo mudado', async () => {
    const changed = { ...sceneEntry, local: 'novo.wallpaper.vue', status: { installed: true, update: true, edited: true, version: '1.0' } }
    let view = scenes
    const installed = { id: 'novo', use: 'novo', file: 'novo.wallpaper.vue', manifest: { ...overview.wallpapers[0]!.manifest, name: 'Aurora' }, entry: changed }
    const { root, click, invoke } = await open({
      read_wallpapers: () => view,
      install_wallpaper: () => void (view = { ...scenes, items: [...scenes.items.slice(0, 2), installed] } as unknown as ScenesView),
      remove_wallpaper: () => undefined,
    })
    await click('Disponíveis 1')
    await click('Baixar')
    expect(invoke).toHaveBeenCalledWith('install_wallpaper', { id: 'novo', keepCopy: false })
    await vi.waitFor(() => expect(root.textContent).toContain('Atualização disponível na galeria: Aurora.'))
    await click('Todos 3')
    await click('Atualizar todos')
    expect(root.textContent).toContain('Você mudou o arquivo de Aurora')
    await click('Guardar o meu como cópia e atualizar')
    expect(invoke).toHaveBeenCalledWith('install_wallpaper', { id: 'novo', keepCopy: true })
    root.querySelectorAll<HTMLButtonElement>('.grid .open')[2]!.click()
    await vi.waitFor(() => expect(root.textContent).toContain('Novo na 1.1: Mais verde'))
    await click('Remover')
    expect(invoke).toHaveBeenCalledWith('remove_wallpaper', { file: 'novo.wallpaper.vue' })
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

  it('troca a URL de uma tela, recarrega e esquece a desconectada', async () => {
    const { root, click, saved, invoke } = await open()
    await click('Telas')
    await click('Site')
    const type = async (index: number, text: string) => {
      const input = root.querySelectorAll<HTMLInputElement>('.content input:not([data-alias])')[index]!
      input.value = text
      input.dispatchEvent(new Event('input'))
      await nextTick()
    }
    await type(0, 'tem espaço')
    await vi.waitFor(() => expect(root.textContent).toContain('URL inválida'))
    await type(0, 'localhost:5173')
    await vi.waitFor(() => expect(root.textContent).not.toContain('URL inválida'))
    await type(1, 'site.com')
    await type(1, '')
    await click('Recarregar')
    expect(invoke).toHaveBeenCalledWith('reload_screen', { id: 'dell' })
    await click('Esquecer')
    expect(root.textContent).not.toContain('Desconectada')
    await click('Salvar')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]).toMatchObject({ defaultURL: null, screens: { dell: 'DELL P2419H' } })
    expect(saved()[0]!.urls).toEqual({ dell: 'localhost:5173' })
    expect(saved()[0]!.contents).toEqual({ dell: { kind: 'site', media: [] } })
  })

  it('dá apelido e perfil fixo a uma tela, e leva a editar esse perfil', async () => {
    const { root, click, saved, invoke } = await open()
    await click('Telas')
    await click('Identificar')
    expect(invoke).toHaveBeenCalledWith('identify_screens', undefined)
    const alias = root.querySelector<HTMLInputElement>('[data-alias]')!
    alias.value = 'Escritório'
    alias.dispatchEvent(new Event('input'))
    await click('Nada')
    expect(root.textContent).toContain('fica o papel de parede do Windows')
    const profile = root.querySelector<HTMLSelectElement>('[data-profile]')!
    profile.value = [...profile.options].at(-1)!.value
    profile.dispatchEvent(new Event('change'))
    await nextTick()
    expect(root.querySelector('[data-screen="dell"]')!.textContent).toContain('Escritório')
    // O que ela mostra é do outro perfil: aqui só dá para ir até ele.
    expect(root.textContent).not.toContain('fica o papel de parede do Windows')
    await click('Salvar e editar esse perfil')
    await vi.waitFor(() => expect(saved()).toHaveLength(1))
    expect(saved()[0]).toMatchObject({ screenAliases: { dell: 'Escritório' }, screenProfiles: { dell: profile.value }, contents: { dell: { kind: 'none' } } })
  })

  it('mostra os parâmetros e leva do guia à seção', async () => {
    const { root, click } = await open()
    await click('Parâmetros')
    const titles = [...root.querySelectorAll('.content h3')].map((h) => h.textContent!.replace(/\s+/g, ' ').trim())
    expect(titles.find((title) => title.includes('Memória'))).toContain('desligado')
    expect(titles.filter((title) => /GPU|Uso|Docker/.test(title))).toHaveLength(3)
    await click('Guia de papéis de parede')
    await click('Ir para Papéis de parede')
    expect(root.querySelector('h1')!.textContent).toBe('Papéis de parede')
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
    const { root, click } = await open({ read_backup: () => ({ available: { profiles: 1 }, canUndo: false, file: '', phase: { kind: 'idle' } }) })
    for (const p of [...GROUPS.flatMap((g) => g.panes), ...FOOTER]) {
      await click(p.title)
      expect(root.querySelector('h1')!.textContent).toBe(p.title)
      await vi.waitFor(() => expect(root.querySelector('.content')!.textContent!.trim(), p.id).not.toBe(''))
    }
  })
})
