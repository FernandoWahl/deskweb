// @vitest-environment happy-dom
// O que um clique faz nos widgets da galeria (modo interação): abrir o app, o link ou trazer o terminal para a frente.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const montados: Vue.App[] = []

function mount(file: string, props: { system?: unknown; context?: unknown; options?: Record<string, unknown> } = {}) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size: { cols: 4, rows: 2, width: 500, height: 300 },
      options: { ...defaultOptions(result.manifest), ...props.options },
      system: props.system ?? {},
      context: props.context ?? null,
      format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  montados.push(app)
  return { el, manifest: result.manifest }
}

const clicar = (el: Element | null) => (el as HTMLElement).click()

describe('cliques nos widgets', () => {
  let open: ReturnType<typeof vi.fn>
  let openApp: ReturnType<typeof vi.fn>
  beforeEach(() => {
    localStorage.clear()
    open = vi.fn()
    openApp = vi.fn()
    vi.stubGlobal('deskweb', { open, openApp })
  })
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
  })

  const sessao = (id: string, state: string, app?: string) => ({ id: `claude:${id}`, source: 'claude', project: id, state, since: Date.now(), updated: Date.now(), app })

  it('Agentes: a sessão traz para a frente o app em que o agente roda; sem app, nada', () => {
    const { el } = mount('agentes.widget.vue', { context: { agents: [sessao('loja', 'waiting', 'com.googlecode.iterm2'), sessao('site', 'working')] } })
    const linhas = el.querySelectorAll('li')
    clicar(linhas[0]!)
    clicar(linhas[1]!)
    expect(openApp.mock.calls).toEqual([['com.googlecode.iterm2']])
    const openAgent = vi.fn()
    vi.stubGlobal('deskweb', { openApp, openAgent })
    clicar(linhas[0]!)
    expect([openAgent.mock.calls, openApp.mock.calls.length]).toEqual([[['claude:loja']], 1])
  })

  it('Agentes: resumo leva a quem espera você antes de quem trabalha', () => {
    const agents = [sessao('a', 'working', 'com.microsoft.VSCode'), sessao('b', 'waiting', 'com.apple.Terminal'), sessao('c', 'waiting')]
    const { el } = mount('agentes-resumo.widget.vue', { context: { agents } })
    clicar(el.querySelector('.card'))
    expect(openApp).toHaveBeenCalledWith('com.apple.Terminal')
  })

  it('Esperando você, Agente em foco e Por projeto levam à sessão que mais pede atenção', () => {
    const agents = [sessao('loja', 'working', 'com.microsoft.VSCode'), { ...sessao('loja', 'waiting', 'com.apple.Terminal'), id: 'claude:pede' }]
    const openAgent = vi.fn()
    vi.stubGlobal('deskweb', { openApp, openAgent })
    clicar(mount('agentes-esperando.widget.vue', { context: { agents } }).el.querySelector('.card'))
    clicar(mount('agente-em-foco.widget.vue', { context: { agents } }).el.querySelector('.card'))
    clicar(mount('agentes-projetos.widget.vue', { context: { agents } }).el.querySelector('li'))
    expect(openAgent.mock.calls).toEqual([['claude:pede'], ['claude:pede'], ['claude:pede']])
  })

  it('App em foco: reabre o app mostrado e não deixa o clique cair no Monitor de Atividade', () => {
    const { el, manifest } = mount('app-em-foco.widget.vue', { system: { activity: { frontApp: 'Mail', frontAppId: 'com.apple.mail', idle: 3 } } })
    expect(manifest.open).toBe('app:com.apple.ActivityMonitor')
    const fora = vi.fn()
    el.addEventListener('click', fora)
    clicar(el.querySelector('.card'))
    expect(openApp).toHaveBeenCalledWith('com.apple.mail')
    expect(fora).not.toHaveBeenCalled()
  })

  it('App em foco: sem saber o app, o clique segue para o "open" do widget', () => {
    const { el } = mount('app-em-foco.widget.vue', { system: { activity: { frontApp: 'DeskWeb', frontAppId: 'me.fwahl.deskweb', idle: 3 } } })
    const fora = vi.fn()
    el.addEventListener('click', fora)
    clicar(el.querySelector('.card'))
    expect(openApp).not.toHaveBeenCalled()
    expect(fora).toHaveBeenCalled()
  })

  it('Cotação: cada moeda abre a sua no Google Finance', async () => {
    localStorage.setItem('deskweb.cotacao.USD-BRL,EUR-BRL,BTC-BRL', JSON.stringify({
      em: Date.now(), cotacoes: [{ moeda: 'USD', valor: 5.4, variacao: 0.1 }, { moeda: 'EUR', valor: 6.1, variacao: -0.2 }],
    }))
    const { el } = mount('cotacao.widget.vue')
    await new Promise((r) => setTimeout(r, 0))
    clicar(el.querySelectorAll('.moeda')[1]!)
    expect(open).toHaveBeenCalledWith('https://www.google.com/finance/quote/EUR-BRL')
  })

  it('Kanban: sem "Abrir … em", usa o endereço da conta que o app manda', async () => {
    vi.stubGlobal('deskweb', { open, openApp, accounts: { k1: 'https://empresa.kanbanize.com' }, fetch: vi.fn(() => new Promise(() => {})) })
    const { el } = mount('kanban-fluxo.widget.vue', { options: { conta: 'k1', board: '7' } })
    clicar(el.querySelector('.card'))
    expect(open).toHaveBeenCalledWith('https://empresa.kanbanize.com/ctrl_board/7')
  })

  it('GitLab: com conta, os links usam o endereço da conta', () => {
    vi.stubGlobal('deskweb', { open, openApp, accounts: { g1: 'https://git.empresa.com' }, fetch: vi.fn(() => new Promise(() => {})) })
    const { el } = mount('gitlab-resumo.widget.vue', { options: { conta: 'g1' } })
    clicar(el.querySelector('.card'))
    expect(open).toHaveBeenCalledWith('https://git.empresa.com/dashboard/merge_requests')
  })
})
