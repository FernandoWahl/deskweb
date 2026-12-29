// @vitest-environment happy-dom
// Widgets de agentes da galeria: leem context.agents e context.inbox, que o app manda (Ajustes › Agentes de IA).
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import type { AgentSession, InboxCard } from '../deskweb/types'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const montados: Vue.App[] = []

afterEach(() => {
  montados.splice(0).forEach((app) => app.unmount())
  vi.unstubAllGlobals()
  document.body.innerHTML = ''
})

function mount(file: string, context: unknown, options: Record<string, unknown> = {}, size = { cols: 4, rows: 4, width: 500, height: 500 }) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size, options: { ...defaultOptions(result.manifest), ...options }, system: {}, context, format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  montados.push(app)
  return el
}

const minutos = (m: number) => Date.now() - m * 60_000
const sessao = (id: string, state: AgentSession['state'], extra: Partial<AgentSession> = {}): AgentSession => ({
  id: `claude:${id}`, source: 'claude', project: id, state, since: minutos(6), updated: minutos(1), ...extra,
})
const agentes = [
  sessao('deskweb', 'waiting', { detail: 'Quer permissão para rodar: swift test', since: minutos(2) }),
  sessao('domus', 'working', { detail: 'Edit: orcamento.ts', since: minutos(14) }),
  sessao('site', 'working', { source: 'codex', id: 'codex:t1' }),
  sessao('tap', 'done', { detail: 'Cask validado', since: minutos(3) }),
  sessao('automacoes', 'error', { detail: 'Limite de uso atingido' }),
]

describe('Agentes', () => {
  it('sem context.agents pede para ligar a conexão', () => {
    expect(mount('agentes.widget.vue', null).textContent).toContain('Ajustes › Agentes de IA')
    expect(mount('agentes.widget.vue', { agents: undefined }).textContent).toContain('Ajustes › Agentes de IA')
  })

  it('lista as sessões com estado, fonte, tempo e detalhe', () => {
    const el = mount('agentes.widget.vue', { agents: agentes })
    const itens = [...el.querySelectorAll('li')]
    expect(itens).toHaveLength(5)
    expect(itens[0]!.className).toBe('waiting')
    expect(itens[0]!.textContent).toContain('esperando você')
    expect(itens[0]!.textContent).toContain('Quer permissão')
    expect(itens[0]!.querySelector('.tempo')?.textContent).toBe('2 min')
    expect(itens[1]!.querySelector('.tempo')?.textContent).toBe('14 min')
    expect(itens[2]!.querySelector('.fonte')?.textContent).toBe('Codex')
    expect(itens[3]!.querySelector('.tempo')?.textContent).toBe('há 3 min')
    expect(el.querySelector('.pede')?.textContent).toBe('1 espera você')
  })

  it('só ativas e sem detalhe', () => {
    const el = mount('agentes.widget.vue', { agents: agentes }, { mostrar: 'ativas', detalhe: false })
    expect(el.querySelectorAll('li')).toHaveLength(3)
    expect(el.querySelector('.detalhe')).toBeNull()
  })

  it('subagentes, tarefas, fixado e filtro por agente e projeto', () => {
    const agents = [
      sessao('api', 'working', { subagents: 2, tasks: { done: 3, total: 7 }, pinned: true }),
      sessao('Loja', 'done', { folder: 'site', source: 'opencode', subagents: 0 }),
    ]
    const itens = [...mount('agentes.widget.vue', { agents }).querySelectorAll('li')]
    expect(itens[0]!.querySelector('.estado')?.textContent).toBe('trabalhando · 2 subagentes · 3 de 7 tarefas')
    expect(itens.map((i) => !!i.querySelector('.pino'))).toEqual([true, false])
    expect(itens[1]!.querySelector('.estado')?.textContent).toBe('terminou')
    const projetos = (options: object) => [...mount('agentes.widget.vue', { agents }, { ...options }).querySelectorAll('b')].map((b) => b.textContent)
    expect(projetos({ agente: 'opencode' })).toEqual(['Loja'])
    expect(projetos({ projeto: 'outro, SITE' })).toEqual(['Loja'])
    expect(projetos({ projeto: ' , ' })).toEqual(['api', 'Loja'])
    expect(projetos({ agente: 'claude', projeto: 'site' })).toEqual([])
    expect(mount('agentes-resumo.widget.vue', { agents }, { projeto: 'loja' }).textContent).toContain('nenhum ativo')
  })

  it('lista vazia e o que não cabe', () => {
    expect(mount('agentes.widget.vue', { agents: [] }).textContent).toContain('Nenhum agente por aqui')
    const pequeno = mount('agentes.widget.vue', { agents: agentes }, {}, { cols: 2, rows: 2, width: 240, height: 180 })
    expect(pequeno.querySelector('.mais')?.textContent).toBe('e mais 3')
    expect(pequeno.querySelector('.fonte')).toBeNull()
  })
})

describe('Agentes: resumo', () => {
  it('destaca quem espera você e conta o resto', () => {
    const el = mount('agentes-resumo.widget.vue', { agents: agentes }, {}, { cols: 1, rows: 1, width: 120, height: 120 })
    expect(el.querySelector('b')?.textContent).toBe('1')
    expect(el.textContent).toContain('esperando você')
    expect(el.querySelector('.extra')?.textContent).toBe('2 trabalhando · 1 erro')
  })

  it('sem ninguém esperando mostra quem trabalha; sem nada, nenhum ativo', () => {
    const trabalhando = mount('agentes-resumo.widget.vue', { agents: [sessao('a', 'working'), sessao('b', 'working')] })
    expect(trabalhando.querySelector('b')?.textContent).toBe('2')
    expect(trabalhando.textContent).toContain('trabalhando')
    expect(mount('agentes-resumo.widget.vue', { agents: [] }).textContent).toContain('nenhum ativo')
    expect(mount('agentes-resumo.widget.vue', null).textContent).toContain('Ligue em Ajustes')
  })
})

describe('Avisos na mesa', () => {
  const card = (id: string, level: InboxCard['level'], extra: Partial<InboxCard> = {}): InboxCard => ({
    id, title: `Card ${id}`, level, created: minutos(5), updated: minutos(5), ...extra,
  })

  it('mostra os cards com nível, texto, origem e hora; tira os vencidos', () => {
    const el = mount('caixa-de-entrada.widget.vue', { inbox: [
      card('a', 'ok', { text: 'Versão 2.4 publicada', source: 'n8n · Deploy', updated: minutos(0) }),
      card('b', 'warning', { source: 'backup.sh' }),
      card('c', 'info', { expires: Date.now() - 1000 }),
    ] })
    const itens = [...el.querySelectorAll('li')]
    expect(itens).toHaveLength(2)
    expect(itens[0]!.className).toBe('ok')
    expect(itens[0]!.textContent).toContain('Versão 2.4 publicada')
    expect(itens[0]!.querySelector('.origem')?.textContent).toBe('n8n · Deploy')
    expect(itens[0]!.querySelector('.tempo')?.textContent).toBe('agora')
    expect(itens[1]!.querySelector('.tempo')?.textContent).toBe('5 min')
    expect(el.querySelector('.quando')?.textContent).toBe('2 avisos')
  })

  it('pergunta com botões, resposta dada e andamento', () => {
    const answer = vi.fn()
    vi.stubGlobal('deskweb', { answer })
    const inbox = [
      card('q', 'info', { buttons: ['Publicar', 'Esperar'] }),
      card('r', 'info', { buttons: ['Sim', 'Não'], answer: 'Não' }),
      card('p', 'info', { progress: 40 }),
    ]
    const el = mount('caixa-de-entrada.widget.vue', { inbox })
    const botoes = [...el.querySelectorAll('button')]
    expect(botoes.map((b) => b.textContent)).toEqual(['Publicar', 'Esperar'])
    botoes[1]!.click()
    expect(answer).toHaveBeenCalledWith('q', 'Esperar')
    expect(el.querySelector('.resposta')?.textContent).toBe('Você respondeu: Não')
    expect(el.querySelector<HTMLElement>('.barra span')!.style.width).toBe('40%')
    const importantes = mount('caixa-de-entrada.widget.vue', { inbox }, { nivel: 'importantes' })
    expect(importantes.querySelectorAll('li')).toHaveLength(1)
    const baixo = mount('caixa-de-entrada.widget.vue', { inbox }, {}, { cols: 4, rows: 2, width: 400, height: 200 })
    expect(baixo.querySelector('.mais')?.textContent).toBe('e mais 2')
  })

  it('só importantes, sem origem, vazio e desligado', () => {
    const el = mount('caixa-de-entrada.widget.vue', { inbox: [card('a', 'info', { source: 'x' }), card('b', 'error', { source: 'y' })] },
      { nivel: 'importantes', origem: false })
    expect(el.querySelectorAll('li')).toHaveLength(1)
    expect(el.querySelector('.origem')).toBeNull()
    expect(mount('caixa-de-entrada.widget.vue', { inbox: [] }).textContent).toContain('Nenhum aviso agora')
    expect(mount('caixa-de-entrada.widget.vue', null).textContent).toContain('Ajustes › Agentes de IA')
  })
})

describe('Agentes: esperando você', () => {
  const FILE = 'agentes-esperando.widget.vue'
  it('mostra quem espera há mais tempo e quantos mais esperam', () => {
    const texto = mount(FILE, { agents: [...agentes, sessao('loja', 'waiting', { detail: 'Posso publicar?', since: minutos(9) })] }).textContent
    expect(texto).toContain('loja')
    expect(texto).toContain('há 9 min')
    expect(texto).toContain('Posso publicar?')
    expect(texto).toContain('mais 1 esperando')
    expect(texto).not.toContain('deskweb')
  })
  it('sem ninguém esperando fica discreto; sem conexão diz onde ligar', () => {
    const el = mount(FILE, { agents: [sessao('a', 'working')] })
    expect(el.textContent).toContain('Ninguém esperando você · 1 trabalhando')
    expect(el.querySelector('.calmo')).not.toBeNull()
    expect(mount(FILE, null).textContent).toContain('Ajustes › Agentes')
  })
})

describe('Agente em foco', () => {
  const FILE = 'agente-em-foco.widget.vue'
  it('acompanha o projeto escolhido, com subagentes e tarefas', () => {
    const agents = [...agentes, sessao('Loja', 'working', { folder: 'loja-web', since: minutos(12), detail: 'rodando os testes', subagents: 2, tasks: { done: 3, total: 5 } })]
    const texto = mount(FILE, { agents }, { projeto: 'loja-web' }).textContent
    for (const parte of ['Loja', 'trabalhando há 12 min', 'rodando os testes', '2 subagentes · 3 de 5 tarefas']) expect(texto).toContain(parte)
    expect(texto).not.toContain('deskweb')
  })
  it('sem escolha mostra quem pede atenção; projeto sem sessão avisa', () => {
    expect(mount(FILE, { agents: agentes }).textContent).toContain('deskweb')
    expect(mount(FILE, { agents: agentes }, { projeto: 'outro' }).textContent).toContain('Nenhuma sessão agora em outro')
  })
})

describe('Agentes: por projeto', () => {
  const FILE = 'agentes-projetos.widget.vue'
  const agents = [sessao('api', 'done'), sessao('site', 'working'), sessao('loja', 'working', { id: 'claude:l1' }), sessao('loja', 'waiting', { id: 'codex:l2', source: 'codex' }), sessao('loja', 'working', { id: 'claude:l3' })]
  it('junta as sessões do projeto, com quem espera você primeiro', () => {
    const linhas = [...mount(FILE, { agents }).querySelectorAll('li')].map((li) => li.textContent)
    expect(linhas).toHaveLength(3)
    expect(linhas[0]).toMatch(/loja.*3 sessões.*1 esperando · 2 trabalhando/s)
    expect(linhas[1]).toMatch(/site.*trabalhando/s)
    expect(linhas[2]).toMatch(/api.*terminou/s)
  })
  it('sem lugar para todos diz quantos sobraram', () => {
    const linhas = [...mount(FILE, { agents }, {}, { cols: 4, rows: 1, width: 500, height: 150 }).querySelectorAll('li')].map((li) => li.textContent)
    expect(linhas).toHaveLength(2)
    expect(linhas[1]).toContain('e mais 2')
  })
})
