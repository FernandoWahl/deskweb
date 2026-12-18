// @vitest-environment happy-dom
// Widgets do GitLab da galeria: token compartilhado, cache, erros e o que cada um escolhe mostrar.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const montados: Vue.App[] = []

async function flush() {
  for (let i = 0; i < 5; i++) await Promise.resolve()
  await new Promise((r) => setTimeout(r, 0))
}

async function mount(file: string, options: Record<string, unknown> = {}, size = { cols: 4, rows: 2, width: 500, height: 300 }) {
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

const minutosAtras = (m: number) => new Date(Date.now() - m * 60_000).toISOString()

const mr = (iid: number, title: string, extra: Record<string, unknown> = {}) => ({
  iid: String(iid), title, draft: false, webUrl: `https://gitlab.com/g/p/-/merge_requests/${iid}`, updatedAt: minutosAtras(30),
  approved: false, approvalsRequired: 2, approvalsLeft: 1, detailedMergeStatus: 'NOT_APPROVED',
  project: { name: 'loja', fullPath: 'acme/loja' }, headPipeline: { status: 'SUCCESS' }, ...extra,
})

const respostaMrs = {
  data: {
    currentUser: {
      username: 'eu',
      revisao: { nodes: [mr(412, 'Corrige cálculo do frete'), mr(97, 'Novo filtro de busca', { draft: true })] },
      atribuidos: { nodes: [] },
      meus: { nodes: [mr(58, 'Campo origem no pedido', { detailedMergeStatus: 'MERGEABLE', approved: true })] },
    },
  },
}

const pipeline = (status: string, ref: string, user: string, stages: [string, string][], minutos = 10) => ({
  status, ref, createdAt: minutosAtras(minutos), finishedAt: status === 'RUNNING' ? null : minutosAtras(minutos - 5), duration: 300,
  user: { username: user }, stages: { nodes: stages.map(([name, s]) => ({ name, status: s })) },
})

const respostaProjetos = {
  data: {
    currentUser: { username: 'eu' },
    recentes: {
      nodes: [
        { name: 'checkout', fullPath: 'acme/checkout', pipelines: { nodes: [pipeline('RUNNING', 'feature/cache', 'eu', [['build', 'success'], ['test', 'running'], ['deploy', 'created']], 4)] } },
        { name: 'site', fullPath: 'acme/site', pipelines: { nodes: [pipeline('FAILED', 'release/2.8.0', 'outra', [['build', 'success'], ['test', 'failed']], 60)] } },
        { name: 'sem-ci', fullPath: 'acme/sem-ci', pipelines: { nodes: [] } },
      ],
    },
  },
}

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 })

/** A mesma impressão da chave que os widgets usam nas chaves do cache. */
function impressao(texto: string): string {
  let h = 0
  for (const ch of texto) h = (h * 31 + ch.codePointAt(0)!) >>> 0
  return h.toString(36)
}

describe('widgets do GitLab', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
  })

  it('sem token avisa e não chama a API', async () => {
    const fetch = vi.fn()
    vi.stubGlobal('fetch', fetch)
    const { el } = await mount('gitlab-mrs.widget.vue')
    expect(el.textContent).toContain('informe o token')
    expect(fetch).not.toHaveBeenCalled()
  })

  it('MRs: mostra as seções, manda o token e usa o cache ao remontar', async () => {
    const fetch = vi.fn(async () => ok(respostaMrs))
    vi.stubGlobal('fetch', fetch)
    const first = await mount('gitlab-mrs.widget.vue', { token: 'glpat-teste' })
    expect(el(first).textContent).toContain('Revisão pedida a você')
    expect(el(first).textContent).toContain('Corrige cálculo do frete')
    expect(el(first).textContent).toContain('pronto p/ merge')
    expect(el(first).textContent).toContain('rascunho')
    const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
    expect(url).toBe('https://gitlab.com/api/graphql')
    expect((init.headers as Record<string, string>).authorization).toBe('Bearer glpat-teste')
    first.app.unmount()

    const second = await mount('gitlab-mrs.widget.vue', { token: 'glpat-teste' })
    expect(el(second).textContent).toContain('Corrige cálculo do frete')
    expect(fetch).toHaveBeenCalledTimes(1)
  })

  it('MRs: sem rascunhos quando a opção está desligada', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => ok(respostaMrs)))
    const { el } = await mount('gitlab-mrs.widget.vue', { token: 't', rascunhos: false })
    expect(el.textContent).not.toContain('Novo filtro de busca')
  })

  it('cada widget usa só o próprio token e apaga o que a versão 1.0 guardava', async () => {
    localStorage.setItem('deskweb.gitlab.token.https://gitlab.com', 'glpat-antigo')
    vi.stubGlobal('fetch', vi.fn(async () => ok(respostaMrs)))
    await mount('gitlab-mrs.widget.vue', { token: 'glpat-meu' })
    expect(localStorage.getItem('deskweb.gitlab.token.https://gitlab.com')).toBeNull()
    expect(JSON.stringify({ ...localStorage })).not.toContain('glpat-meu')
    const fetch = vi.fn(async () => ok(respostaProjetos))
    vi.stubGlobal('fetch', fetch)
    const { el } = await mount('gitlab-pipelines.widget.vue')
    expect(fetch).not.toHaveBeenCalled()
    expect(el.textContent).toContain('informe o token')
  })

  it('token recusado (401) pede para conferir', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => new Response('{}', { status: 401 })))
    const { el } = await mount('gitlab-mrs.widget.vue', { token: 'errado' })
    expect(el.textContent).toContain('recusou a chave')
  })

  it('sem rede, com cache vencido, mantém a lista e avisa', async () => {
    localStorage.setItem(`deskweb.gitlab.mrs.https://gitlab.com#${impressao('t')}`, JSON.stringify({
      em: Date.now() - 60 * 60_000,
      dados: { revisao: [{ id: 'x', iid: '1', titulo: 'MR guardado', rascunho: false, quando: minutosAtras(90), projeto: 'loja', caminho: 'acme/loja', pipeline: 'ok', exigidas: 0, faltam: 0, pronto: false }], atribuidos: [], meus: [] },
    }))
    vi.stubGlobal('fetch', vi.fn(async () => { throw new TypeError('offline') }))
    const { el } = await mount('gitlab-mrs.widget.vue', { token: 't' })
    expect(el.textContent).toContain('MR guardado')
    expect(el.textContent).toContain('sem conexão')
  })

  it('pipelines: etapa da falha, etapa atual e projetos sem CI de fora', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => ok(respostaProjetos)))
    const { el } = await mount('gitlab-pipelines.widget.vue', { token: 't' }, { cols: 2, rows: 3, width: 312, height: 474 })
    expect(el.textContent).toContain('falhou em test')
    expect(el.textContent).toContain('test · 1 de 3 etapas')
    expect(el.textContent).not.toContain('sem-ci')
  })

  it('pipelines e pipeline em andamento dividem a mesma busca', async () => {
    const fetch = vi.fn(async () => ok(respostaProjetos))
    vi.stubGlobal('fetch', fetch)
    await mount('gitlab-pipelines.widget.vue', { token: 't' })
    const { el } = await mount('gitlab-andamento.widget.vue', { token: 't' })
    expect(fetch).toHaveBeenCalledTimes(1)
    expect(el.textContent).toContain('checkout · feature/cache')
    expect(el.textContent).toContain('deploy')
  })

  it('em andamento: só as minhas por padrão; desligado, considera as dos outros', async () => {
    const soDosOutros = JSON.parse(JSON.stringify(respostaProjetos))
    soDosOutros.data.recentes.nodes[0].pipelines.nodes[0].user.username = 'outra'
    vi.stubGlobal('fetch', vi.fn(async () => ok(soDosOutros)))
    const minhas = await mount('gitlab-andamento.widget.vue', { token: 't' })
    expect(minhas.el.textContent).toContain('Nenhuma pipeline sua')
    localStorage.clear()
    const todas = await mount('gitlab-andamento.widget.vue', { token: 't', minhas: false })
    expect(todas.el.textContent).toContain('checkout')
  })

  it('resumo conta MRs para revisar, falhas e pipelines rodando', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => ok({
      data: {
        currentUser: { username: 'eu', revisao: { count: 3 }, meus: { count: 2 } },
        recentes: { nodes: [
          { name: 'a', fullPath: 'acme/a', pipelines: { nodes: [{ status: 'FAILED' }] } },
          { name: 'b', fullPath: 'acme/b', pipelines: { nodes: [{ status: 'RUNNING' }] } },
          { name: 'c', fullPath: 'acme/c', pipelines: { nodes: [{ status: 'SUCCESS' }] } },
        ] },
      },
    })))
    const { el } = await mount('gitlab-resumo.widget.vue', { token: 't' }, { cols: 2, rows: 1, width: 312, height: 150 })
    const texto = el.textContent!.replace(/\s+/g, ' ')
    expect(texto).toContain('3para revisar')
    expect(texto).toContain('1falha')
    expect(texto).toContain('1rodando')
  })
})

function el(m: { el: HTMLElement }) {
  return m.el
}

describe('links dos widgets do GitLab', () => {
  let open: ReturnType<typeof vi.fn>
  beforeEach(() => {
    localStorage.clear()
    open = vi.fn()
    vi.stubGlobal('deskweb', { open })
  })
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
  })

  it('andamento: o clique abre a pipeline pelo número; as outras abrem a sua', async () => {
    const comId = (id: number, p: ReturnType<typeof pipeline>) => ({ id: `gid://gitlab/Ci::Pipeline/${id}`, ...p })
    const resposta = {
      data: {
        currentUser: { username: 'eu' },
        recentes: {
          nodes: [
            { name: 'checkout', fullPath: 'acme/checkout', pipelines: { nodes: [comId(901, pipeline('RUNNING', 'feature/cache', 'eu', [['build', 'running']], 2))] } },
            { name: 'site', fullPath: 'acme/site', pipelines: { nodes: [comId(55, pipeline('PENDING', 'main', 'eu', [['build', 'created']], 5))] } },
          ],
        },
      },
    }
    vi.stubGlobal('fetch', vi.fn(async () => ok(resposta)))
    const { el } = await mount('gitlab-andamento.widget.vue', { token: 't' })
    ;(el.querySelector('.outra') as HTMLElement).click()
    expect(open).toHaveBeenLastCalledWith('https://gitlab.com/acme/site/-/pipelines/55')
    expect(open).toHaveBeenCalledTimes(1)
    ;(el.querySelector('.card') as HTMLElement).click()
    expect(open).toHaveBeenLastCalledWith('https://gitlab.com/acme/checkout/-/pipelines/901')
  })

  it('resumo: o clique abre os MRs que esperam a sua revisão', async () => {
    const resposta = { data: { currentUser: { username: 'eu', revisao: { count: 2 }, meus: { count: 1 } }, recentes: { nodes: [] } } }
    vi.stubGlobal('fetch', vi.fn(async () => ok(resposta)))
    const { el } = await mount('gitlab-resumo.widget.vue', { token: 't', url: 'https://git.empresa.com/' })
    ;(el.querySelector('.card') as HTMLElement).click()
    expect(open).toHaveBeenCalledWith('https://git.empresa.com/dashboard/merge_requests?reviewer_username=eu')
  })
})
