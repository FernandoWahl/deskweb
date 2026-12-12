// @vitest-environment happy-dom
// Widgets do GitHub da galeria: token só no widget, consulta, erros e o que cada um mostra.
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

async function mount(file: string, options: Record<string, unknown> = {}) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size: { cols: 4, rows: 2, width: 500, height: 300 },
      options: { ...defaultOptions(result.manifest), ...options },
      system: {},
      context: null,
      format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  montados.push(app)
  await flush()
  return el
}

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 })
const minutosAtras = (m: number) => new Date(Date.now() - m * 60_000).toISOString()

const pr = (number: number, title: string, extra: Record<string, unknown> = {}) => ({
  number, title, isDraft: false, url: `https://github.com/acme/loja/pull/${number}`, updatedAt: minutosAtras(30),
  reviewDecision: 'REVIEW_REQUIRED', mergeable: 'MERGEABLE', repository: { name: 'loja', nameWithOwner: 'acme/loja' },
  commits: { nodes: [{ commit: { statusCheckRollup: { state: 'SUCCESS' } } }] }, ...extra,
})

const respostaPrs = {
  data: {
    viewer: { login: 'eu' },
    revisao: { nodes: [pr(412, 'Corrige cálculo do frete'), {}] },
    atribuidos: { nodes: [] },
    meus: { nodes: [pr(58, 'Campo origem no pedido', { reviewDecision: 'APPROVED' }), pr(60, 'Rascunho do cache', { isDraft: true })] },
  },
}

describe('widgets do GitHub', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
  })

  it('PRs: sem token pede o token e não consulta nada', async () => {
    const fetch = vi.fn()
    vi.stubGlobal('fetch', fetch)
    const el = await mount('github-prs.widget.vue')
    expect(el.textContent).toContain('Informe o token do GitHub')
    expect(fetch).not.toHaveBeenCalled()
  })

  it('PRs: mostra revisão pedida e os seus, com selos, e não guarda o token', async () => {
    const fetch = vi.fn(async () => ok(respostaPrs))
    vi.stubGlobal('fetch', fetch)
    const el = await mount('github-prs.widget.vue', { token: 'ghp_segredo' })
    const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
    expect(url).toBe('https://api.github.com/graphql')
    expect((init.headers as Record<string, string>).authorization).toBe('Bearer ghp_segredo')
    const texto = el.textContent!
    expect(texto).toContain('Corrige cálculo do frete')
    expect(texto).toContain('#412')
    expect(texto).toContain('aprovado')
    expect(texto).toContain('rascunho')
    expect(texto).toContain('1 para você · 2 seus')
    const guardado = Object.keys(localStorage).map((k) => k + localStorage.getItem(k)).join()
    expect(guardado).not.toContain('ghp_segredo')
  })

  it('PRs: GitHub Enterprise usa /api/graphql do próprio endereço', async () => {
    const fetch = vi.fn(async () => ok(respostaPrs))
    vi.stubGlobal('fetch', fetch)
    await mount('github-prs.widget.vue', { token: 't', url: 'https://git.empresa.com/' })
    expect(String((fetch.mock.calls[0] as unknown[])[0])).toBe('https://git.empresa.com/api/graphql')
  })

  it('PRs: token recusado vira mensagem clara', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => new Response('{}', { status: 401 })))
    const el = await mount('github-prs.widget.vue', { token: 'velho' })
    expect(el.textContent).toContain('O GitHub recusou o token')
  })

  it('Actions: última execução de cada repositório, rodando e falhas primeiro', async () => {
    const run = (status: string, conclusion: string | null, name: string, branch: string) => ({
      workflow_runs: [{ name, display_title: 'commit', head_branch: branch, status, conclusion, actor: { login: 'eu' }, updated_at: minutosAtras(5) }],
    })
    const fetch = vi.fn(async (url: string) => {
      if (url.includes('/acme/loja/')) return ok(run('completed', 'success', 'CI', 'main'))
      if (url.includes('/acme/site/')) return ok(run('in_progress', null, 'Deploy', 'release'))
      if (url.includes('/acme/api/')) return ok(run('completed', 'failure', 'Testes', 'feature/x'))
      if (url.includes('/acme/sem-ci/')) return ok({ workflow_runs: [] })
      return new Response('{}', { status: 404 })
    })
    vi.stubGlobal('fetch', fetch)
    const el = await mount('github-actions.widget.vue', { token: 't', repositorios: 'acme/loja, acme/site, acme/api, acme/sem-ci, acme/apagado', branch: '' })
    const nomes = [...el.querySelectorAll('.run .nome')].map((n) => n.firstChild!.textContent!.trim())
    expect(nomes).toEqual(['site', 'api', 'loja', 'apagado'])
    expect(el.textContent).toContain('1 rodando · 1 falhou')
    expect(el.textContent).toContain('sem acesso ao repositório')
    expect(el.textContent).not.toContain('sem-ci')
  })

  it('Actions: sem lista usa os repositórios do último push e filtra a branch', async () => {
    const fetch = vi.fn(async (url: string) => {
      if (url.includes('/user/repos')) return ok([{ full_name: 'eu/app' }])
      return ok({ workflow_runs: [] })
    })
    vi.stubGlobal('fetch', fetch)
    await mount('github-actions.widget.vue', { token: 't', branch: 'main' })
    const urls = fetch.mock.calls.map((c) => String(c[0]))
    expect(urls[0]).toBe('https://api.github.com/user/repos?sort=pushed&per_page=6')
    expect(urls[1]).toBe('https://api.github.com/repos/eu/app/actions/runs?per_page=1&branch=main')
  })
})
