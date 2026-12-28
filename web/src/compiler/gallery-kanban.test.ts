// @vitest-environment happy-dom
// Widgets de kanban da galeria (API v2 do Businessmap/Kanbanize, direto ou por um proxy com os mesmos caminhos):
// configuração compartilhada, chave opcional, cache dividido, contagens e erros.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const PROXY = 'http://proxy.local/kanban'
const montados: Vue.App[] = []

async function flush() {
  for (let i = 0; i < 8; i++) await Promise.resolve()
  await new Promise((r) => setTimeout(r, 0))
  for (let i = 0; i < 8; i++) await Promise.resolve()
  await new Promise((r) => setTimeout(r, 0))
}

async function mount(file: string, options: Record<string, unknown> = {}, size = { cols: 4, rows: 3, width: 500, height: 474 }) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size,
      options: { ...defaultOptions(result.manifest), ...options },
      system: {},
      context: null,
      format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  montados.push(app)
  await flush()
  return { el, app }
}

const diasAtras = (d: number) => new Date(Date.now() - d * 86_400_000).toISOString()

// Board 10: "Ideias" (backlog), "A fazer" (pedido), "Fazendo" (em andamento, limite 2, com a filha "Revisão") e "Feito".
const estrutura = {
  name: 'Time de produto',
  workflow_order: [1],
  workflows: { 1: { type: 0, is_enabled: 1, name: 'Cards', top_columns: [50, 100, 200, 300], bottom_columns: [], section_columns: { 1: [50], 2: [100], 3: [200], 4: [300] } } },
  columns: {
    50: { workflow_id: 1, section: 1, parent_column_id: null, name: 'Ideias', limit: 0 },
    100: { workflow_id: 1, section: 2, parent_column_id: null, name: 'A fazer', limit: 0 },
    200: { workflow_id: 1, section: 3, parent_column_id: null, name: 'Fazendo', limit: 2 },
    201: { workflow_id: 1, section: 3, parent_column_id: 200, name: 'Revisão', limit: 0 },
    300: { workflow_id: 1, section: 4, parent_column_id: null, name: 'Feito', limit: 0 },
  },
  child_columns: { 200: [201] },
}

const card = (id: number, title: string, extra: Record<string, unknown> = {}) => ({
  card_id: id, custom_id: `T-${id}`, title, board_id: 10, owner_user_id: 7, column_id: 200, section: 3,
  is_blocked: 0, block_reason: null, deadline: null, in_current_position_since: diasAtras(1), ...extra,
})

const meusCards = [
  card(1, 'Tela de login', { is_blocked: 1, block_reason: { comment: 'aguardando API' } }),
  card(2, 'Relatório mensal', { deadline: diasAtras(2) }),
  card(3, 'Ajuste no cadastro', { column_id: 201, in_current_position_since: diasAtras(9) }),
  card(4, 'Nova busca', { column_id: 100, section: 2 }),
  card(5, 'Ideia guardada', { column_id: 50, section: 1 }),
]
const cardsDoBoard = [...meusCards, card(6, 'Card de outra pessoa', { owner_user_id: 8, is_blocked: 1 })]

function api(rotas: Record<string, unknown> = {}) {
  return vi.fn(async (url: string) => {
    const caminho = new URL(url).pathname.replace(/^\/kanban/, '')
    const q = new URL(url).searchParams
    if (caminho in rotas) return rotas[caminho] as Response
    if (caminho === '/api/v2/me') return ok({ data: { user_id: 7, username: 'eu' } })
    if (caminho === '/api/v2/boards/10/currentStructure') return ok({ data: estrutura })
    if (caminho === '/api/v2/cards') {
      const lista = q.get('owner_user_ids') ? meusCards : cardsDoBoard
      return ok({ data: { pagination: { all_pages: 1 }, data: lista } })
    }
    return new Response('{}', { status: 404 })
  })
}
const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 })
const chamadas = (fetch: ReturnType<typeof api>) => fetch.mock.calls.map((c) => String(c[0]))
const cabecalhos = (fetch: ReturnType<typeof api>, i = 0) => ((fetch.mock.calls[i] as unknown[])[1] as RequestInit).headers as Record<string, string>
const texto = (el: HTMLElement) => el.textContent!.replace(/\s+/g, ' ')

describe('widgets de kanban', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
  })

  it('sem endereço avisa e não chama nada', async () => {
    const fetch = api()
    vi.stubGlobal('fetch', fetch)
    const { el } = await mount('kanban-meus.widget.vue')
    expect(el.textContent).toContain('informe o endereço')
    expect(fetch).not.toHaveBeenCalled()
  })

  it('meus cards: pelo proxy, sem chave, agrupa por coluna e marca bloqueio, atraso e tempo parado', async () => {
    const fetch = api()
    vi.stubGlobal('fetch', fetch)
    const { el } = await mount('kanban-meus.widget.vue', { endereco: `${PROXY}/`, board: '10' })
    const urls = chamadas(fetch)
    expect(urls[0]).toBe(`${PROXY}/api/v2/me`)
    expect(urls[1]).toContain(`${PROXY}/api/v2/cards?owner_user_ids=7&board_ids=10&state=active`)
    expect(urls[2]).toBe(`${PROXY}/api/v2/boards/10/currentStructure`)
    expect(cabecalhos(fetch)).toEqual({})
    const t = texto(el)
    expect(t).toContain('A fazer')
    expect(t).toContain('Fazendo')
    expect(t).toContain('bloqueado: aguardando API')
    expect(t).toContain('atrasado 2 d')
    expect(t).toContain('9 d na coluna')
    expect(t).not.toContain('Ideia guardada') // backlog fica de fora por padrão
  })

  it('meus cards com backlog ligado mostra os do backlog', async () => {
    vi.stubGlobal('fetch', api())
    const { el } = await mount('kanban-meus.widget.vue', { endereco: PROXY, board: '10', backlog: true })
    expect(el.textContent).toContain('Ideia guardada')
  })

  it('a chave vai no cabeçalho apikey; widgets com a mesma conexão dividem o cache e nada é compartilhado escondido', async () => {
    localStorage.setItem('deskweb.kanban.chave', 'chave-antiga')
    const fetch = api()
    vi.stubGlobal('fetch', fetch)
    await mount('kanban-meus.widget.vue', { endereco: PROXY, chave: 'chave-teste', board: '10' })
    expect(cabecalhos(fetch)).toEqual({ apikey: 'chave-teste' })
    expect(localStorage.getItem('deskweb.kanban.chave')).toBeNull()
    expect(JSON.stringify({ ...localStorage })).not.toContain('chave-teste')
    const antes = fetch.mock.calls.length
    const { el } = await mount('kanban-resumo.widget.vue', { endereco: PROXY, chave: 'chave-teste', board: '10' }, { cols: 2, rows: 1, width: 312, height: 150 })
    expect(fetch.mock.calls.length).toBe(antes)
    const t = texto(el)
    expect(t).toContain('3em andamento')
    expect(t).toContain('1bloqueado')
    expect(t).toContain('1atrasado')
    const vazio = await mount('kanban-resumo.widget.vue', {}, { cols: 2, rows: 1, width: 312, height: 150 })
    expect(vazio.el.textContent).toContain('informe o endereço')
    expect(fetch.mock.calls.length).toBe(antes)
  })

  it('outra chave no mesmo endereço não usa o que a primeira guardou', async () => {
    const fetch = api()
    vi.stubGlobal('fetch', fetch)
    await mount('kanban-meus.widget.vue', { endereco: PROXY, chave: 'chave-a', board: '10' })
    const antes = fetch.mock.calls.length
    await mount('kanban-meus.widget.vue', { endereco: PROXY, chave: 'chave-b', board: '10' })
    expect(fetch.mock.calls.length).toBeGreaterThan(antes)
  })

  it('fluxo: soma as colunas filhas na mãe e destaca a que passou do limite', async () => {
    vi.stubGlobal('fetch', api())
    const { el } = await mount('kanban-fluxo.widget.vue', { endereco: PROXY, board: '10' }, { cols: 4, rows: 1, width: 636, height: 150 })
    const t = texto(el)
    expect(t).toContain('Time de produto')
    expect(t).toContain('Fazendo4/2')
    expect(t).toContain('A fazer1')
    expect(t).not.toContain('Feito')
    expect(t).not.toContain('Ideias')
    expect(el.querySelector('.col.acima')!.textContent).toContain('Fazendo')
    // Com algum bloqueado, toda coluna reserva a linha "bloq.": nada fica desalinhado.
    const colunas = [...el.querySelectorAll('.col')]
    expect(colunas.some((c) => c.querySelector('.bloq.ruim'))).toBe(true)
    expect(colunas.every((c) => c.querySelector('.bloq'))).toBe(true)
  })

  it('fluxo sem board pede o número do board', async () => {
    const fetch = api()
    vi.stubGlobal('fetch', fetch)
    const { el } = await mount('kanban-fluxo.widget.vue', { endereco: PROXY })
    expect(el.textContent).toContain('Informe o número do board')
    expect(fetch).not.toHaveBeenCalled()
  })

  it('atenção: bloqueados primeiro, depois atrasados e parados; "só os meus" tira os dos outros', async () => {
    vi.stubGlobal('fetch', api())
    const todos = await mount('kanban-atencao.widget.vue', { endereco: PROXY, board: '10' })
    const nomes = [...todos.el.querySelectorAll('.nome')].map((n) => n.textContent)
    expect(nomes.slice(0, 2).sort()).toEqual(['Card de outra pessoa', 'Tela de login'])
    expect(nomes[2]).toBe('Relatório mensal')
    expect(nomes[3]).toBe('Ajuste no cadastro')
    expect(todos.el.textContent).toContain('Revisão')

    const meus = await mount('kanban-atencao.widget.vue', { endereco: PROXY, board: '10', meus: true })
    expect(meus.el.textContent).not.toContain('Card de outra pessoa')
  })

  it('chave recusada (401) pede para conferir', async () => {
    vi.stubGlobal('fetch', api({ '/api/v2/me': new Response('{}', { status: 401 }) }))
    const { el } = await mount('kanban-meus.widget.vue', { endereco: PROXY, board: '10' })
    expect(el.textContent).toContain('chave de API foi recusada')
  })

  it('chave válida de quem não tem acesso à API (A000) não manda conferir a chave', async () => {
    vi.stubGlobal('fetch', api({ '/api/v2/me': new Response('{"error":{"code":"A000"}}', { status: 401 }) }))
    const { el } = await mount('kanban-meus.widget.vue', { endereco: PROXY, board: '10' })
    expect(el.textContent).toContain('seu usuário não tem acesso à API')
  })

  it('sem resposta (CORS ou rede) explica que direto no Kanbanize é preciso um proxy', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new TypeError('Failed to fetch') }))
    const { el } = await mount('kanban-meus.widget.vue', { endereco: 'https://empresa.kanbanize.com', board: '10' })
    expect(el.textContent).toContain('use um proxy')
  })

  it('fluxo e resumo: com "Abrir o board em", o clique abre o board; sem ela, nada', async () => {
    const open = vi.fn()
    vi.stubGlobal('deskweb', { open })
    vi.stubGlobal('fetch', api())
    const fluxo = await mount('kanban-fluxo.widget.vue', { endereco: PROXY, board: '10', abrir: 'https://empresa.kanbanize.com/' })
    ;(fluxo.el.querySelector('.card') as HTMLElement).click()
    expect(open).toHaveBeenLastCalledWith('https://empresa.kanbanize.com/ctrl_board/10')

    // Sem board escolhido: os seus cards são todos do mesmo board, então abre ele.
    const resumo = await mount('kanban-resumo.widget.vue', { endereco: PROXY, abrir: 'https://empresa.kanbanize.com' }, { cols: 2, rows: 1, width: 250, height: 120 })
    ;(resumo.el.querySelector('.card') as HTMLElement).click()
    expect(open).toHaveBeenLastCalledWith('https://empresa.kanbanize.com/ctrl_board/10')

    open.mockClear()
    const semLink = await mount('kanban-fluxo.widget.vue', { endereco: PROXY, board: '10', abrir: 'javascript:alert(1)' })
    ;(semLink.el.querySelector('.card') as HTMLElement).click()
    expect(open).not.toHaveBeenCalled()
  })
})
