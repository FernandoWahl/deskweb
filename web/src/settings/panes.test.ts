// Telas dos Ajustes e janelas pequenas, montadas sozinhas com respostas falsas do app.
import { readdirSync, readFileSync } from 'node:fs'
import { createApp, h, nextTick, reactive, type App, type Component } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { setFormat } from '../i18n/format'
import AgentsPane from './AgentsPane.vue'
import McpPane from './McpPane.vue'
import CalendarSection from './CalendarSection.vue'
import EnergyPane from './EnergyPane.vue'
import GalleryPane from './GalleryPane.vue'
import ImportWidget from './ImportWidget.vue'
import { createModel } from './model'
import NewsApp from './NewsApp.vue'
import { parseNotes } from './notes'
import OptionField from './OptionField.vue'
import ProfileRules from './ProfileRules.vue'
import ProfilesPane from './ProfilesPane.vue'
import WallpapersPane from './WallpapersPane.vue'
import WidgetField from './WidgetField.vue'
import WidgetOptionsApp from './WidgetOptionsApp.vue'
import WidgetPickerApp from './WidgetPickerApp.vue'
import WidgetsPane from './WidgetsPane.vue'

type Answers = Record<string, unknown>
let app: App | undefined
afterEach(() => {
  app?.unmount()
  app = undefined
  document.body.replaceChildren()
  setFormat(null)
  vi.unstubAllGlobals()
})

const format = { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', temperatureUnit: 'celsius', windUnit: 'kmh', dateStyle: 'auto', firstWeekday: 1 }

/** Uma função em `answers` é chamada com os argumentos; o resto é a própria resposta. */
function backend(answers: Answers) {
  const all: Answers = { read_settings: { format }, ...answers }
  const invoke = vi.fn(async (command: string, args?: unknown) => {
    const answer = all[command]
    return typeof answer === 'function' ? answer(args) : answer
  })
  vi.stubGlobal('__TAURI__', { core: { invoke } })
  return invoke
}

function mount(component: Component, props: Record<string, unknown> = {}) {
  const root = document.body.appendChild(document.createElement('div'))
  app = createApp({ render: () => h(component, props) })
  app.mount(root)
  const find = <T extends Element = HTMLInputElement>(selector: string) => root.querySelector<T>(selector)!
  const button = (text: string) => [...root.querySelectorAll('button')].find((b) => b.textContent!.trim() === text || b.getAttribute('aria-label') === text)!
  const click = async (text: string) => {
    button(text).click()
    await nextTick()
  }
  const set = async (field: Element, value: string, event = 'change') => {
    ;(field as HTMLInputElement).value = value
    field.dispatchEvent(new Event(event))
    await nextTick()
  }
  const shows = (text: string) => vi.waitFor(() => expect(root.textContent!.replace(/\s+/g, ' ')).toContain(text))
  return { root, find, button, click, set, shows }
}

const manifest = {
  name: 'Nota', description: 'Texto livre', icon: 'note', network: true,
  size: { default: { w: 2, h: 2 }, min: { w: 1, h: 1 }, max: { w: 4, h: 4 } },
  options: [{ key: 'texto', type: 'text', label: 'Texto', default: '' }],
}

it('todo campo dos Ajustes tem o nome ligado a ele', () => {
  // O Sonar não vê o <label> dentro de SettingRow (regra desligada em sonar-project.properties); este teste vê.
  for (const file of readdirSync(__dirname).filter((f) => f.endsWith('.vue'))) {
    const source = readFileSync(`${__dirname}/${file}`, 'utf8')
    for (const [field, id] of source.matchAll(/<(?:input|select|textarea)\b[^>]*?\sid="([^"]+)"[^>]*/g)) {
      const named = source.includes(`for="${id}"`) || /aria-label(ledby)?=/.test(field)
      expect(named, `${file}: #${id}`).toBe(true)
    }
  }
})

it('texto com muitos colchetes não trava as notas da versão', () => {
  const started = performance.now()
  parseNotes('[a]('.repeat(50_000))
  parseNotes('['.repeat(100_000))
  expect(performance.now() - started).toBeLessThan(1000)
})

describe('janela de adicionar widgets', () => {
  const library = [
    { id: 'user:nota', file: 'nota.widget.vue', title: 'Nota', screens: 1, manifest },
    { id: 'user:hora', file: 'hora.widget.vue', title: 'Hora', screens: 0, manifest: { ...manifest, network: false, options: [] } },
    { id: 'user:quebrado', file: 'quebrado.widget.vue', title: 'Quebrado', screens: 0, error: 'erro' },
  ]
  const screens = [
    { screen: { id: 'dell', name: 'DELL', index: 1 }, items: [{ id: 'i1', widget: 'user:nota' }] },
    { screen: { id: 'lg', name: 'LG', index: 2 }, items: [] },
  ]
  const view = { loaded: true, editing: true, library, screens }
  const open = (answers: Answers = {}) => {
    vi.stubGlobal('deskwebArguments', { screen: 'dell' })
    const invoke = backend({ read_widgets: view, ...answers })
    return { invoke, ...mount(WidgetPickerApp) }
  }

  it('busca, põe na tela e abre as opções de quem tem', async () => {
    const { invoke, root, find, set, shows } = open({ add_widget: ['novo', view] })
    await shows('Adicionar widgets em DELL')
    const items = () => [...root.querySelectorAll('.items > button')].map((b) => b.querySelector('strong')!.textContent)
    expect(items()).toEqual(['Nota', 'Hora'])
    expect(root.textContent).toContain('· 1 nesta tela')
    await set(find('input'), 'hora', 'input')
    expect(items()).toEqual(['Hora'])
    find<HTMLElement>('.items > button').click()
    await shows('Hora entrou na tela.')
    expect(invoke).not.toHaveBeenCalledWith('open_widget_options', expect.anything())
    await set(find('input'), 'nota', 'input')
    find<HTMLElement>('.items > button').click()
    await shows('Nota entrou na tela.')
    expect(invoke).toHaveBeenCalledWith('open_widget_options', { instance: 'novo', screen: 'dell' })
  })

  it('avisa quando não cabe ou dá erro', async () => {
    let answer: () => unknown = () => [null, view]
    const { find, shows } = open({ add_widget: () => answer() })
    await shows('Nota')
    find<HTMLElement>('.items > button').click()
    await shows('Não há espaço livre para Nota nessa tela.')
    answer = () => Promise.reject('tela sumiu')
    find<HTMLElement>('.items > button').click()
    await shows('tela sumiu')
    expect(find('footer .bad')).not.toBeNull()
  })

  it('sem widgets, leva à galeria e sai da edição', async () => {
    const { invoke, click, shows } = open({ read_widgets: { ...view, library: [] } })
    await shows('Nenhum widget instalado ainda.')
    await click('Abrir a Galeria de widgets')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(invoke).toHaveBeenCalledWith('edit_widgets', { on: false })
  })

  it('fecha quando a edição termina', async () => {
    const { invoke } = open({ read_widgets: { ...view, editing: false } })
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
  })
})

describe('janela de opções do widget', () => {
  const options = { manifest, chosen: { texto: 'a' }, defaults: { texto: '' }, accounts: [], size: { w: 2, h: 2 } }
  const open = (answers: Answers) => {
    vi.stubGlobal('deskwebArguments', { instance: 'i1', screen: 'dell' })
    const invoke = backend({ read_widget_options: options, ...answers })
    return { invoke, ...mount(WidgetOptionsApp) }
  }

  it('grava e fecha; se não gravar, continua aberta com o erro', async () => {
    let fail = true
    const { invoke, find, shows } = open({ set_widget_options: () => (fail ? Promise.reject('disco cheio') : undefined) })
    await shows('Nota')
    find('form').dispatchEvent(new Event('submit'))
    await shows('disco cheio')
    expect(invoke).not.toHaveBeenCalledWith('close_window', undefined)
    fail = false
    find('form').dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('close_window', undefined))
    expect(invoke).toHaveBeenCalledWith('set_widget_options', { instance: 'i1', screen: 'dell', options: { texto: 'a' } })
  })

  it('diz quando o widget saiu da tela', async () => {
    const { shows } = open({ read_widget_options: null })
    await shows('Este widget não tem opções ou não está mais na tela.')
  })
})

describe('campos de opção', () => {
  function field(option: Record<string, unknown>, value: unknown, accounts: unknown[] = []) {
    const state = reactive({ modelValue: value, option: { key: 'x', label: 'Campo', default: '', ...option }, accounts, 'onUpdate:modelValue': (v: unknown) => (state.modelValue = v) })
    return { state, ...mount({ render: () => h(WidgetField, state as never) }) }
  }

  it('número fica entre o mínimo e o máximo, e texto vazio volta ao que era', async () => {
    const { state, find, set } = field({ type: 'number', min: 1, max: 10, unit: 'min' }, 5)
    await set(find('input'), '50')
    expect(state.modelValue).toBe(10)
    await set(find('input'), '')
    expect([state.modelValue, find('input').value]).toEqual([10, '10'])
  })

  it('conta apagada continua à vista até a pessoa escolher outra', async () => {
    const accounts = [{ id: 'a', name: 'Casa', service: 'github' }, { id: 'b', name: 'Outra', service: 'gitlab' }]
    const { state, root, find, set } = field({ type: 'text', account: 'github' }, 'sumiu', accounts)
    const names = () => [...root.querySelectorAll('option')].map((o) => o.textContent)
    expect(names()).toEqual(['Nenhuma', 'Conta apagada', 'Casa'])
    await set(find('select'), 'a')
    expect(state.modelValue).toBe('a')
    expect(names()).toEqual(['Nenhuma', 'Casa'])
  })

  it('esconde e mostra um segredo', async () => {
    const { find, click } = field({ type: 'text', secret: true }, 'abc')
    expect(find('input').type).toBe('password')
    await click('Mostrar')
    expect(find('input').type).toBe('text')
    await click('Esconder')
    expect(find('input').type).toBe('password')
  })

  it.each([
    [{ type: 'toggle' }, false, 'input[role=switch]', 'click', true],
    [{ type: 'choice', choices: [{ value: 'a', label: 'Uma escolha comprida demais' }, { value: 'b', label: 'Outra escolha comprida' }] }, 'a', 'select', 'b', 'b'],
    [{ type: 'date' }, '2026-01-01', 'input[type=date]', '2027-01-01', '2027-01-01'],
    [{ type: 'color' }, '#000000', 'input[type=color]', '#ffffff', '#ffffff'],
    [{ type: 'text', format: 'time' }, '08:00', 'input[type=time]', '09:30', '09:30'],
    [{ type: 'text', multiline: true }, 'a', 'textarea', 'b', 'b'],
  ])('%o', async (option, before, selector, typed, after) => {
    const { state, find, set } = field({ help: 'Ajuda', required: true, ...option }, before)
    if (typed === 'click') find(selector).click()
    else await set(find(selector), typed, selector === 'select' ? 'change' : 'input')
    expect(state.modelValue).toBe(after)
  })

  it.each([
    [{ type: 'multiselect', choices: [{ value: 'a', label: 'A' }, { value: 'b', label: 'B' }] }, ['b'], 'input', 'click', ['a', 'b']],
    [{ type: 'toggle' }, false, 'input', 'click', true],
    [{ type: 'select', choices: [{ value: 'a', label: 'A' }, { value: 'b', label: 'B' }] }, 'a', 'select', 'b', 'b'],
    [{ type: 'range', min: 0, max: 10, unit: '%' }, 2, 'input', '7', 7],
    [{ type: 'number', min: 0, max: 10 }, 2, 'input', '7', 7],
    [{ type: 'color' }, '#000000', 'input', '#ffffff', '#ffffff'],
    [{ type: 'text' }, 'a', 'input', 'b', 'b'],
  ])('do papel de parede: %o', async (def, value, selector, typed, expected) => {
    const change = vi.fn()
    const { find, set } = mount(OptionField, { def: { label: 'Campo', help: 'Ajuda', ...def }, value, onChange: change })
    if (typed === 'click') find(selector).click()
    else await set(find(selector), typed)
    expect(change).toHaveBeenLastCalledWith(expected)
  })

  it('arrastar mostra o número sem gravar', async () => {
    const change = vi.fn()
    const { find, set } = mount(OptionField, { def: { type: 'range', label: 'Campo', min: 0, max: 10, unit: '%' }, value: 2, onChange: change })
    await set(find('input'), '7', 'input')
    expect(find('output').textContent).toBe('7 %')
    expect(change).not.toHaveBeenCalled()
  })
})

it('mostra as novidades, com negrito, e fecha', async () => {
  const invoke = backend({ read_news: { version: '1.0', notes: '## Novo\n- **Backup**: pronto' } })
  const { root, click, shows } = mount(NewsApp)
  await shows('DeskWeb 1.0')
  expect(root.querySelector('h2')!.textContent).toBe('Novo')
  expect(root.querySelector('.bullet strong')!.textContent).toBe('Backup')
  await click('Ver no GitHub')
  await click('Fechar')
  expect(invoke).toHaveBeenCalledWith('open_release', undefined)
  expect(invoke).toHaveBeenCalledWith('close_window', undefined)
})

it('versão sem notas diz que foram ajustes internos', async () => {
  backend({ read_news: { version: '1.0', notes: '' } })
  await mount(NewsApp).shows('Ajustes internos.')
})

it('avisa que a agenda ligada só começa ao salvar', async () => {
  const source = { id: '1', name: 'Casa', url: 'https://a.com/b.ics', color: '#0a78d6' }
  backend({ read_calendars: [{ source, events: null, problem: null }, { source: { ...source, id: '2', name: 'Fora' }, events: null, problem: 'Sem conexão' }], remove_calendar: () => Promise.reject('disco cheio') })
  const { find, click, shows } = mount(CalendarSection, { modelValue: true, saved: false })
  await shows('Clique em Salvar para começar.')
  await shows('Sem conexão')
  await click('Remover Casa')
  await click('Cancelar')
  expect(find('dialog')).toBeNull()
  await click('Remover Casa')
  find<HTMLElement>('dialog .danger').click()
  await shows('Não deu certo: disco cheio')
})

describe('galeria de widgets', () => {
  const entry = (id: string, more: object = {}) => ({
    id, name: id.toUpperCase(), description: `Sobre ${id}`, category: 'time', version: '2.0', file: `${id}.widget.vue`, size: [2, 1], network: true, changes: null,
    author: 'Ana', github: null, preview: null, status: { installed: false, update: false, edited: false, version: null }, local: null, busy: false, ...more,
  })
  const edited = entry('hora', { local: 'hora.widget.vue', status: { installed: true, update: true, edited: true, version: '1.0' } })
  const local = { id: 'user:hora', file: 'hora.widget.vue', title: 'Hora', screens: 2, manifest }
  const gallery = { items: [edited, entry('cpu', { group: 'computer.system' })], library: [local], loading: false, bulk: null, import: null, fetched: Date.now(), error: null, folder: 'C:\\w' }
  const open = async (answers: Answers = {}) => {
    const go = vi.fn()
    // Uma cópia por leitura: a tela marca `busy` no item enquanto instala.
    const invoke = backend({ read_gallery: () => structuredClone(gallery), ...answers })
    const page = mount(GalleryPane, { model: {}, onGo: go })
    await vi.waitFor(() => expect(page.root.textContent).not.toBe(''))
    return { invoke, go, ...page }
  }

  it('filtra por categoria e por busca', async () => {
    const { root, find, set } = await open()
    const names = () => [...root.querySelectorAll('.grid strong')].map((e) => e.textContent)
    await set(find('input[type=search]'), 'cpu', 'input')
    expect(names()).toEqual(['CPU'])
    await set(find('select'), 'computer.network')
    expect(names()).toEqual([])
    expect(root.textContent).toContain('Nenhum widget com esse filtro.')
    await set(find('input[type=search]'), '', 'input')
    for (const group of ['computer', 'computer.system']) {
      await set(find('select'), group)
      expect(names()).toEqual(['CPU'])
    }
  })

  it('mantém o arquivo mudado, ou descarta as mudanças', async () => {
    const { invoke, find, click } = await open()
    await click('Atualizar todos')
    await click('Cancelar')
    expect(find('dialog')).toBeNull()
    await click('Atualizar')
    await click('Manter a minha e não avisar desta versão')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('skip_widget_update', { id: 'hora' }))
    await click('Atualizar')
    await click('Atualizar e descartar as minhas mudanças')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('install_widget', { id: 'hora', keepCopy: false }))
  })

  it('diz por que não instalou e baixa os que faltam', async () => {
    const { invoke, click, shows } = await open({ install_widget: () => Promise.reject('sem rede'), install_missing_widgets: null })
    await click('Instalar CPU')
    await shows('Não foi possível instalar CPU: sem rede')
    await click('Baixar todos')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('install_missing_widgets', undefined))
  })

  it('nos detalhes, exporta, abre o arquivo e apaga', async () => {
    let path: string | null = 'C:\\x.vue'
    const { invoke, go, root, find, click, shows } = await open({ export_widget: () => path, show_widget_file: () => Promise.reject('sumiu') })
    find<HTMLElement>('.grid .open').click()
    await shows('Em 2 telas')
    await click('Exportar…')
    await shows('Exportado para C:\\x.vue.')
    path = null
    await click('Exportar…')
    await vi.waitFor(() => expect(root.textContent).not.toContain('Exportado'))
    await click('Mostrar no Explorador')
    await shows('Não deu certo: sumiu')
    await click('Editar no app padrão')
    await click('Ver código na galeria')
    expect(invoke).toHaveBeenCalledWith('open_widget_file', { id: 'user:hora' })
    expect(invoke).toHaveBeenCalledWith('open_gallery_source', { id: 'hora' })
    await click('Pôr nas telas…')
    expect(go).toHaveBeenCalledWith('widgets')
    await click('Apagar…')
    expect(root.textContent).toContain('Ele está em 2 telas e sai delas.')
    await click('Cancelar')
    await click('Apagar…')
    await click('Apagar')
    await shows('foi para a Lixeira.')
    expect(invoke).toHaveBeenCalledWith('delete_widget', { id: 'user:hora' })
  })

  it('confirma a importação e mostra o arquivo novo', async () => {
    const preview = { file: 'nota.widget.vue', target: 'nota-2.widget.vue', renamed: true, sameName: true, widget: { manifest } }
    let pending: unknown = preview
    const { click, shows } = await open({
      read_gallery: () => ({ ...structuredClone(gallery), import: pending }),
      finish_import: () => ((pending = null), 'nota-2.widget.vue'),
    })
    await shows('Já existe um arquivo com esse nome')
    await shows('Este widget declara que usa a internet.')
    await click('Importar')
    await shows('Importado como nota-2.widget.vue.')
  })

  it('sem lista, explica; velha, recarrega', async () => {
    const { invoke, shows } = await open({ read_gallery: { ...gallery, items: [], library: [], fetched: null, error: 'offline' }, refresh_gallery: () => Promise.reject('offline') })
    await shows('A galeria não carregou.')
    await shows('Não foi possível atualizar a lista: offline')
    expect(invoke).toHaveBeenCalledWith('refresh_gallery', undefined)
  })
})

it('importar um arquivo com erro mostra o erro', async () => {
  const finish = vi.fn()
  const { root, click } = mount(ImportWidget, { preview: { file: 'a', target: 'a.widget.vue', renamed: false, sameName: false, widget: { error: 'linha 3' } }, onFinish: finish })
  expect(root.textContent).toContain('O arquivo tem um erro')
  expect(root.textContent).toContain('linha 3')
  await click('Cancelar')
  expect(finish).toHaveBeenCalledWith(false)
})

describe('regras de perfil', () => {
  const profile = (id: string, name: string) => ({ id, name, symbol: 'star', color: 'gray', urls: {}, page: {}, widgets: {}, meeting: { action: 'none', calendars: [] } })
  const rule = { id: 'r1', profileID: 'p2', weekdays: [2, 3], start: 540, end: 1080, skipHolidays: true }
  const view = {
    profiles: [profile('default', 'Padrão'), profile('p2', 'Trabalho')], active: 'default',
    schedule: { enabled: true, wifiRules: [{ id: 'w1', ssid: 'Casa', profileID: 'default' }], rules: [rule, { ...rule, id: 'r2', start: 600, end: 660, skipHolidays: false }], fallbackProfile: 'default' },
    overlaps: [{ loser: 'r1', winner: 'r2' }], reason: { kind: 'manual' }, chosen: false, calendars: ['Feriados'], wifi: { name: 'Casa', denied: true },
  }
  type Plan = typeof view.schedule & { holidayCalendar?: string }

  it('cada controle muda só a sua parte da agenda', async () => {
    const invoke = backend({})
    const change = vi.fn()
    const calendars = vi.fn()
    const { root, find, click, set } = mount(ProfileRules, { view, onChange: change, onCalendars: calendars })
    const last = () => change.mock.lastCall![0] as Plan
    expect(root.textContent).toContain('No trecho em comum vale “Trabalho” (10:00–11:00)')

    const [wifi, ...times] = root.querySelectorAll('.rule')
    await set(wifi!.querySelector('input')!, ' Escritório ')
    expect(last().wifiRules[0]!.ssid).toBe('Escritório')
    await set(wifi!.querySelector('select')!, 'p2')
    expect(last().wifiRules[0]!.profileID).toBe('p2')
    wifi!.querySelector<HTMLElement>('.remove')!.click()
    expect(last().wifiRules).toEqual([])
    find<HTMLElement>('[data-add=wifi]').click()
    expect(last().wifiRules[1]!.ssid).toBe('') // a rede atual já tem regra

    const [first] = times
    const days = first!.querySelectorAll<HTMLElement>('.days button')
    days[1]!.click()
    expect(last().rules[0]!.weekdays).toEqual([3])
    days[0]!.click()
    expect(last().rules[0]!.weekdays).toEqual([1, 2, 3])
    const [start, end] = first!.querySelectorAll('input[type=time]')
    await set(start!, '08:30')
    expect(last().rules[0]!.start).toBe(510)
    await set(end!, '19:00')
    expect(last().rules[0]!.end).toBe(1140)
    const calls = change.mock.calls.length
    await set(start!, '')
    expect(change).toHaveBeenCalledTimes(calls)
    await set(first!.querySelector('select')!, 'default')
    expect(last().rules[0]!.profileID).toBe('default')
    first!.querySelector<HTMLElement>('.remove')!.click()
    expect(last().rules.map((r) => r.id)).toEqual(['r2'])

    find('.holidays input').click()
    expect(last().rules[0]!.skipHolidays).toBe(false)
    await set(find('#holidays'), 'Feriados')
    expect(last().holidayCalendar).toBe('Feriados')
    await set(find('#fallback'), 'p2')
    expect(last().fallbackProfile).toBe('p2')
    await click('Adicionar calendário…')
    expect(calendars).toHaveBeenCalled()
    await click('Abrir Configurações do Windows')
    expect(invoke).toHaveBeenCalledWith('open_place', { place: 'location' })
  })

  it('duplica, renomeia e apaga um perfil', async () => {
    const work = { ...profile('p2', 'Trabalho'), defaultURL: 'site.com', urls: { dell: 'a.com' }, widgets: { lg: { widgets: [{}] }, dell: { widgets: [{}, {}] } } }
    const profiles = { ...view, profiles: [view.profiles[0], work] }
    const settings = { screenAliases: {}, page: { formats: {} } }
    const overview = { format, settings, editing: 'default', profiles, wallpapers: [], wallpaperId: 'mar', connected: [{ id: 'dell', name: 'DELL', index: 1 }] }
    const invoke = backend({ read_settings: overview, create_profile: ['p2', profiles], update_profile: profiles, delete_profile: () => Promise.reject('disco cheio') })
    const model = createModel()
    await model.load()
    const go = vi.fn()
    const { root, find, click, set, shows } = mount(ProfilesPane, { model, onGo: go })
    root.querySelectorAll<HTMLElement>('.pick')[1]!.click()
    await shows('DELL: 2 · lg: 1')
    await shows('Padrão: site.com · 1 tela com URL própria')
    await click('Duplicar')
    expect(invoke).toHaveBeenCalledWith('create_profile', expect.objectContaining({ name: 'Trabalho (cópia)', source: 'p2', activate: false }))
    await set(find('#profile-name'), 'Foco', 'input')
    find('form').dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('update_profile', { id: 'p2', name: 'Foco' }))
    await click('Apagar')
    await click('Cancelar')
    expect(find('dialog')).toBeNull()
    await click('Apagar')
    find<HTMLElement>('dialog .danger').click()
    await shows('Não deu certo: disco cheio')
  })
})

describe('agentes de IA', () => {
  const view = {
    settings: { enabled: true, port: 47823, token: 'dw_0123456789abcdef', forgetAfterMinutes: 30, allowCards: true, allowWidgets: true, allowScreens: false, projects: [] as object[] },
    status: { running: false, error: 'porta em uso' },
    hooks: { claude: 'connected', codex: 'off', cursor: 'off', agy: 'off', gemini: 'off', copilot: 'off', opencode: 'off' },
    sessions: [{ id: 's', source: 'claude', project: 'loja', state: 'waiting', detail: '', since: 1, updated: 1 }],
    cards: [{ id: 'c1', title: 'Deploy', source: 'ci', updated: 1 }],
  }

  it('troca a porta e o token, copia e limpa a mesa', async () => {
    const write = vi.fn(async (text: string) => (text.startsWith('dw_') ? Promise.reject('sem acesso') : undefined))
    vi.stubGlobal('navigator', { ...navigator, clipboard: { writeText: write } })
    const invoke = backend({
      read_agents: view, new_agent_token: view, forget_agents: view, remove_cards: view, set_agent_hooks: view,
      save_agents: ({ settings }: { settings: object }) => ({ ...view, settings }),
    })
    const { root, find, click, set, shows } = mount(AgentsPane)
    await shows('porta em uso')
    await click('Detalhes')
    await set(find('#agents-port'), '80', 'input')
    find('form').dispatchEvent(new Event('submit'))
    await shows('Porta inválida')
    await set(find('#agents-port'), '5000', 'input')
    find('form').dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('save_agents', { settings: { ...view.settings, port: 5000 } }))
    await click('Mostrar')
    await shows('dw_0123456789abcdef')
    await click('Copiar exemplo')
    await shows('Copiado.')
    expect(write.mock.lastCall![0]).toContain("Authorization = 'Bearer dw_0123456789abcdef'")
    ;[...root.querySelectorAll('button')].filter((b) => b.textContent === 'Copiar')[1]!.click()
    await shows('Não deu certo: sem acesso')
    await set(find('#agents-forget'), '60')
    await click('Remover')
    await shows('Claude Code desconectado.')
    expect(invoke).toHaveBeenCalledWith('set_agent_hooks', { agent: 'claude', on: false })
    await click('Gerar outro')
    await click('Tirar da mesa')
    await click('Limpar')
    await click('Esquecer todas')
    for (const command of ['new_agent_token', 'forget_agents']) expect(invoke).toHaveBeenCalledWith(command, undefined)
    expect(invoke).toHaveBeenCalledWith('remove_cards', { id: 'c1' })
    expect(invoke).toHaveBeenCalledWith('remove_cards', { id: undefined })
  })

  it('dá apelido, fixa, silencia e volta a mostrar', async () => {
    const projects = [{ path: 'C:\\c\\site', alias: 'Loja', pinned: true, muted: true }]
    const session = (id: string, extra: object) => ({ id, source: 'opencode', project: id, state: 'working', since: 1, updated: 1, ...extra })
    const answer = {
      ...view, settings: { ...view.settings, projects }, hooks: { ...view.hooks, claude: 'outdated' },
      sessions: [
        session('api', { detail: 'Edit: a.ts', subagents: 1, tasks: { done: 3, total: 7 } }),
        session('web', { cwd: 'C:\\c\\site\\web', muted: true }),
        session('solta', { muted: true }),
      ],
    }
    const invoke = backend({ read_agents: answer, save_agents: answer, edit_agent_project: answer, mute_agent_session: answer, set_agent_hooks: answer })
    const { root, find, click, set, shows } = mount(AgentsPane)
    await shows('1 subagente · 3 de 7 tarefas · Edit: a.ts')
    expect(root.textContent).toContain('Silenciados (2)')
    expect(root.textContent).toContain('Loja (site)')
    await click('Dar apelido ao projeto')
    await set(find('#agents-alias'), 'Loja nova', 'input')
    find('form.alias').dispatchEvent(new Event('submit'))
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('edit_agent_project', { session: 'api', change: { alias: 'Loja nova' } }))
    await vi.waitFor(() => expect(find('form.alias')).toBeNull())
    await click('Fixar projeto')
    expect(invoke).toHaveBeenCalledWith('edit_agent_project', { session: 'api', change: { pinned: true } })
    await click('Silenciar projeto')
    expect(invoke).toHaveBeenCalledWith('edit_agent_project', { session: 'api', change: { muted: true } })
    await click('Silenciar esta sessão')
    expect(invoke).toHaveBeenCalledWith('mute_agent_session', { session: 'api', muted: true })
    ;[...root.querySelectorAll('button')].filter((b) => b.textContent === 'Voltar a mostrar').forEach((b) => b.click())
    expect(invoke).toHaveBeenCalledWith('save_agents', { settings: { ...answer.settings, projects: [{ ...projects[0], muted: false }] } })
    expect(invoke).toHaveBeenCalledWith('mute_agent_session', { session: 'solta', muted: false })
    await click('Atualizar')
    await shows('Claude Code conectado.')
    expect(invoke).toHaveBeenCalledWith('set_agent_hooks', { agent: 'claude', on: true })
  })

  it('no MCP, copia o comando e a configuração com o token e muda as permissões', async () => {
    const write = vi.fn(async (_: string) => undefined)
    vi.stubGlobal('navigator', { ...navigator, clipboard: { writeText: write } })
    const invoke = backend({ read_agents: view, save_agents: ({ settings }: { settings: object }) => ({ ...view, settings }) })
    const { root, find, click, shows } = mount(McpPane)
    await shows('create_backup')
    expect(root.textContent).not.toContain(view.settings.token)
    await click('Copiar comando')
    await vi.waitFor(() => expect(write.mock.lastCall![0]).toContain('Authorization: Bearer dw_0123456789abcdef'))
    await click('Cursor e outros')
    await click('Copiar configuração')
    await vi.waitFor(() => expect(JSON.parse(write.mock.lastCall![0]).mcpServers.deskweb).toEqual({
      url: 'http://127.0.0.1:47823/mcp', headers: { Authorization: 'Bearer dw_0123456789abcdef' },
    }))
    find('#allowScreens').click()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('save_agents', { settings: { ...view.settings, allowScreens: true } }))
  })
})

describe('telas que usam o rascunho', () => {
  const wallpaper = { name: 'Mar', category: 'sky', description: 'Ondas', version: '1.0', capabilities: [], options: { clock: { type: 'toggle', label: 'Relógio', default: true } } }
  const settings = {
    page: { opacity: 1, widgetOpacity: 1, wallpaperId: 'mar', wallpaperOptions: { clock: false }, formats: {}, energy: { pauseWhenCovered: true, battery: 'low', pauseOnLowPower: true, motion: 'full', batteryMotion: 'full' } },
    followsLocation: false,
  }
  const overview = { format, settings, editing: 'default', profiles: { active: 'default', profiles: [] }, wallpapers: [{ id: 'mar', manifest: wallpaper }], wallpaperId: 'mar', connected: [] }
  const open = async (component: Component, answers: Answers) => {
    const invoke = backend({ read_settings: () => structuredClone(overview), ...answers })
    const model = createModel()
    await model.load()
    const go = vi.fn()
    return { invoke, model, go, ...mount(component, { model, onGo: go }) }
  }

  it('pausa e retoma na hora', async () => {
    const reason = { title: 'Pausado', detail: 'Por você' }
    const status = (paused: boolean) => ({ enabled: true, reason: paused ? reason : null, system: { power: { hasBattery: true, pluggedIn: false, percent: 40 } } })
    const { invoke, model, click, shows } = await open(EnergyPane, { read_status: status(false), set_paused: ({ paused }: { paused: boolean }) => status(paused) })
    await model.refreshStatus()
    await shows('Bateria · 40%')
    await click('Pausar agora')
    await shows('Por você')
    await click('Retomar agora')
    await shows('Nenhuma regra ativa agora')
    expect(invoke).toHaveBeenCalledWith('set_paused', { paused: false })
  })

  it('muda a grade, os ícones e os widgets de uma tela', async () => {
    const screen = (id: string, items: object[], layer: object) => ({ screen: { id, name: id.toUpperCase(), index: 1 }, layer, blocked: { why: 'url' }, grid: { columns: 12, rows: 6, cell: 100, reserved: null }, items })
    const view = {
      loaded: true, desktopIcons: true, editing: false, enabled: true, library: [{ id: 'user:nota', file: 'nota.widget.vue', title: 'Nota', screens: 1, manifest }],
      screens: [
        screen('dell', [{ id: 'i1', widget: 'user:nota', x: 0, y: 0, w: 2, h: 2 }, { id: 'i2', widget: 'app', shortcut: 'C:\\a.exe', title: 'App', missing: true, x: 4, y: 0, w: 1, h: 1 }], { iconColumns: 1, cellMin: 90, cellMax: 120 }),
        screen('lg', [], { iconColumns: 0 }),
      ],
    }
    let options: unknown = { manifest, chosen: { texto: 'a' }, defaults: {}, accounts: [], size: { w: 2, h: 2 } }
    const { invoke, go, root, find, click, set, shows } = await open(WidgetsPane, {
      read_widgets: view, set_grid: view, set_desktop_icons: view, add_widget: ['i3', view], read_widget_options: () => options,
      remove_widget: () => Promise.reject('em uso'), set_widget_options: () => Promise.reject('disco cheio'),
    })
    await shows('Não está mais em C:\\a.exe')
    const choice = () => (invoke.mock.calls.filter(([c]) => c === 'set_grid').at(-1)![1] as { choice: object }).choice
    await set(find('#grid-rows'), '0')
    expect(choice()).toMatchObject({ rows: null, iconColumns: 1 })
    await set(find('select[aria-label=Colunas]'), '2')
    expect(choice()).toMatchObject({ iconColumns: 2 })
    await set(find('select[aria-label=Linhas]'), '3')
    expect(choice()).toMatchObject({ iconRows: 3 })
    const [low, high] = root.querySelectorAll('.cell input')
    await set(low!, '130')
    expect(choice()).toMatchObject({ cellMin: 130, cellMax: 130 })
    await set(high!, '80')
    expect(choice()).toMatchObject({ cellMin: 80, cellMax: 80 })
    await click('Padrão')
    expect(choice()).toMatchObject({ cellMin: null, cellMax: null })
    find('#desktop-icons').click()
    expect(invoke).toHaveBeenCalledWith('set_desktop_icons', { on: false, profile: 'default' })
    await click('Editar posições')
    expect(invoke).toHaveBeenCalledWith('edit_widgets', { on: true })
    await click('Remover da tela: Nota')
    await shows('Não deu certo: em uso')

    await set(find('select[aria-label="Adicionar widget"]'), 'user:nota')
    await vi.waitFor(() => expect(find('dialog form')).not.toBeNull())
    find('dialog form').dispatchEvent(new Event('submit'))
    await shows('disco cheio')
    await click('Cancelar')
    options = null
    await click('Opções… Nota')
    expect(find('dialog')).toBeNull()
    await set(find('select[aria-label="Adicionar widget"]'), 'gallery')
    expect(go).toHaveBeenCalledWith('gallery')
    await click('LG')
    await shows('Nenhum widget nesta tela.')
  })

  it('sem tela conectada, diz isso', async () => {
    const { shows } = await open(WidgetsPane, { read_widgets: { loaded: true, library: [], screens: [] } })
    await shows('Nenhuma tela conectada.')
  })

  it('filtra, ajusta e remove papéis de parede', async () => {
    const entry = { id: 'novo', name: 'Aurora', description: 'Luzes', category: 'sky', version: '1.1', file: 'novo.wallpaper.vue', interactive: true, capabilities: [], lockScreen: true, changes: 'Mais verde', author: 'Ana', github: null, preview: null, status: { installed: true, update: true, edited: true, version: '1.0' }, local: 'novo.wallpaper.vue', busy: false }
    const scenes = {
      items: [{ id: 'mar', use: 'mar', bundled: true, manifest: wallpaper }, { id: 'novo', use: 'novo', file: 'novo.wallpaper.vue', manifest: { ...wallpaper, name: 'Aurora' }, entry }],
      loading: false, fetched: null, error: 'offline', automatic: true,
    }
    const { invoke, model, root, find, click, set, shows } = await open(WallpapersPane, {
      read_wallpapers: () => structuredClone(scenes), refresh_wallpapers: () => Promise.reject('offline'), install_wallpaper: () => Promise.reject('sem rede'),
    })
    await shows('Não deu certo: offline')
    await set(find('input[type=range]'), '50', 'input')
    expect(model.draft.value!.page.opacity).toBe(0.5)
    await set(find('input[type=search]'), 'nada disso', 'input')
    await shows('Nenhum papel de parede encontrado.')
    await set(find('input[type=search]'), '', 'input')
    find('input[type=checkbox]').click()
    expect(invoke).toHaveBeenCalledWith('set_wallpaper_updates', { on: false })

    await click('Atualizar')
    await click('Cancelar')
    await click('Atualizar')
    await click('Manter o meu e não avisar desta versão')
    expect(invoke).toHaveBeenCalledWith('skip_wallpaper_update', { id: 'novo' })
    await click('Atualizar')
    await click('Atualizar e descartar as minhas mudanças')
    await shows('Não foi possível instalar Aurora: sem rede')

    await click('Configurar…')
    await click('Restaurar padrões')
    expect(model.draft.value!.page.wallpaperOptions).toBeUndefined()
    find('.field input').click()
    expect(model.draft.value!.page.wallpaperOptions).toEqual({ clock: false })
    find<HTMLElement>('.back').click()
    await nextTick()

    root.querySelectorAll<HTMLElement>('.grid .open')[1]!.click()
    await shows('Responde a cliques no modo interação')
    await click('Mostrar no Explorador')
    await click('Ver código')
    expect(invoke).toHaveBeenCalledWith('show_wallpaper_file', { file: 'novo.wallpaper.vue' })
    expect(invoke).toHaveBeenCalledWith('open_wallpaper_source', { id: 'novo' })
    await click('Usar')
    expect(model.draft.value!.page.wallpaperId).toBe('novo')
    await click('Remover')
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('remove_wallpaper', { file: 'novo.wallpaper.vue' }))
  })
})
