// @vitest-environment happy-dom
// Widgets com conta (Ajustes › Contas): chamam deskweb.fetch com o caminho da API, nunca o fetch direto,
// e explicam quando a conta sumiu ou o app é antigo.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const montados: Vue.App[] = []
type Janela = { deskweb?: { fetch?: unknown } }

async function flush() {
  for (let i = 0; i < 6; i++) await Promise.resolve()
  await new Promise((r) => setTimeout(r, 0))
}

async function mount(file: string, options: Record<string, unknown>) {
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

const resposta = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status })

describe('widgets com conta', () => {
  let direto: ReturnType<typeof vi.fn>
  beforeEach(() => {
    localStorage.clear()
    direto = vi.fn()
    vi.stubGlobal('fetch', direto)
  })
  afterEach(() => {
    while (montados.length) montados.pop()!.unmount()
    vi.unstubAllGlobals()
    delete (window as Janela).deskweb
  })

  it('GitHub: a conta vai no deskweb.fetch para /graphql, sem token e sem fetch direto', async () => {
    const pelaConta = vi.fn(async () => resposta({ data: { viewer: { login: 'eu' }, revisao: { nodes: [] }, atribuidos: { nodes: [] }, meus: { nodes: [] } } }))
    ;(window as Janela).deskweb = { fetch: pelaConta }
    const el = await mount('github-prs.widget.vue', { conta: 'c1' })
    expect(pelaConta).toHaveBeenCalledWith('c1', '/graphql', expect.objectContaining({ method: 'POST' }))
    expect(direto).not.toHaveBeenCalled()
    expect(el.textContent).toContain('Nenhum PR aberto')
  })

  it('GitLab: a conta chama /api/graphql pelo app', async () => {
    const pelaConta = vi.fn(async () => resposta({ data: { currentUser: { username: 'eu', revisao: { nodes: [] }, atribuidos: { nodes: [] }, meus: { nodes: [] } } } }))
    ;(window as Janela).deskweb = { fetch: pelaConta }
    await mount('gitlab-mrs.widget.vue', { conta: 'c2' })
    expect((pelaConta.mock.calls[0] as unknown[]).slice(0, 2)).toEqual(['c2', '/api/graphql'])
    expect(direto).not.toHaveBeenCalled()
  })

  it('Kanbanize: com conta não precisa de endereço nem de proxy', async () => {
    const pelaConta = vi.fn(async (_c: string, caminho: string) => resposta(caminho.startsWith('/api/v2/me') ? { data: { user_id: 7 } } : { data: { data: [] } }))
    ;(window as Janela).deskweb = { fetch: pelaConta }
    await mount('kanban-meus.widget.vue', { conta: 'c3', endereco: '' })
    const caminhos = pelaConta.mock.calls.map((c) => c[1] as string)
    expect(caminhos[0]).toBe('/api/v2/me')
    expect(caminhos.every((c) => c.startsWith('/api/v2/'))).toBe(true)
    expect(direto).not.toHaveBeenCalled()
  })

  it('conta apagada e app antigo viram mensagens claras', async () => {
    ;(window as Janela).deskweb = { fetch: vi.fn(async () => { throw Object.assign(new Error('sumiu'), { code: 'account-missing' }) }) }
    expect((await mount('github-actions.widget.vue', { conta: 'velha', repositorios: 'a/b' })).textContent).toContain('A conta escolhida não existe mais')
    ;(window as Janela).deskweb = {}
    expect((await mount('gitlab-pipelines.widget.vue', { conta: 'c' })).textContent).toContain('Atualize o DeskWeb')
  })
})
