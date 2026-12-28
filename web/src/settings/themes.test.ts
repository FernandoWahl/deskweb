import { createApp, h, nextTick } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import type { ThemeCard } from './app'
import type { Model } from './model'
import ThemesPane from './ThemesPane.vue'

const card = (key: string | null, extra: Partial<ThemeCard> = {}): ThemeCard => ({
  key, name: key ?? 'Mesa da Ana', author: '', contents: ['Céu · Lago', 'Nota'], blocks: [{ x: 0, y: 0, w: 2, h: 2 }], unknown: [], preview: null, github: false, active: false, ...extra,
})

let close = () => {}
afterEach(() => {
  close()
  vi.unstubAllGlobals()
})

async function mount(view: object, answers: Record<string, unknown> = {}) {
  const all: Record<string, unknown> = { read_themes: { builtIn: [card('dev')], received: [], open: null, error: null, profile: 'Padrão', ...view }, ...answers }
  const invoke = vi.fn(async (command: string, _args?: unknown) => all[command])
  vi.stubGlobal('__TAURI__', { core: { invoke } })
  const root = document.body.appendChild(document.createElement('div'))
  const load = vi.fn(async () => {})
  const app = createApp({ render: () => h(ThemesPane, { model: { load } as unknown as Model }) })
  app.mount(root)
  close = () => (app.unmount(), root.remove())
  const button = (text: string, inside: ParentNode = root) => [...inside.querySelectorAll('button')].find((b) => b.textContent?.trim() === text)!
  await vi.waitFor(() => expect(root.querySelector('article')).not.toBeNull())
  await vi.waitFor(() => expect(button('Abrir tema…').disabled).toBe(false))
  const dialog = () => root.querySelector('dialog')
  return { root, invoke, load, button, dialog }
}

describe('Temas', () => {
  it('confirma antes de usar um tema pronto e oferece voltar', async () => {
    const { root, invoke, load, button, dialog } = await mount({}, { use_theme: { missing: ['cpu'], previous: { id: 'default', name: 'Padrão' } } })
    button('Usar tema').click()
    await nextTick()
    expect(invoke).not.toHaveBeenCalledWith('use_theme', expect.anything())
    expect(dialog()!.textContent).toContain('O perfil “Padrão” fica como está')
    button('Usar tema', dialog()!).click()
    await vi.waitFor(() => expect(root.textContent).toContain('O tema “dev” está em uso'))
    expect(invoke).toHaveBeenCalledWith('use_theme', { key: 'dev', accepted: [] })
    expect(root.textContent).toContain('nem na Galeria: cpu.')
    expect(load).toHaveBeenCalled()
    await vi.waitFor(() => expect(button('Abrir tema…').disabled).toBe(false))
    button('Voltar para “Padrão”').click()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('activate_profile', { id: 'default' }))
  })

  it('código de fora da Galeria começa desmarcado e só vai com o aceite', async () => {
    const open = card(null, { unknown: [{ name: 'meu.widget.vue', source: 'código do widget' }] })
    const { invoke, button, dialog } = await mount({ open }, { use_theme: { missing: [], previous: null } })
    await vi.waitFor(() => expect(dialog()).not.toBeNull())
    const box = dialog()!.querySelector<HTMLInputElement>('input[type=checkbox]')!
    expect(box.checked).toBe(false)
    button('Ver o código', dialog()!).click()
    await nextTick()
    expect(dialog()!.querySelector('textarea')!.value).toBe('código do widget')
    box.click()
    await nextTick()
    button('Usar tema', dialog()!).click()
    await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('use_theme', { key: null, accepted: ['meu.widget.vue'] }))
  })

  it('compartilha com as fotos desmarcadas', async () => {
    const { root, invoke, button, dialog } = await mount({}, { preview_share: { contents: ['Fotos e vídeos'], own: [], media: 3 }, share_theme: 'praia.deskwebtheme' })
    button('Compartilhar minha mesa…').click()
    await vi.waitFor(() => expect(dialog()).not.toBeNull())
    await vi.waitFor(() => expect(button('Cancelar', dialog()!).disabled).toBe(false))
    expect(dialog()!.querySelector<HTMLInputElement>('input[type=checkbox]')!.checked).toBe(false)
    expect(button('Salvar arquivo…', dialog()!).disabled).toBe(true)
    const name = dialog()!.querySelector<HTMLInputElement>('input[type=text]')!
    name.value = 'Praia'
    name.dispatchEvent(new Event('input'))
    await nextTick()
    dialog()!.querySelector('form')!.dispatchEvent(new Event('submit', { cancelable: true }))
    await vi.waitFor(() => expect(root.textContent).toContain('Tema salvo em “praia.deskwebtheme”'))
    expect(invoke).toHaveBeenCalledWith('share_theme', { name: 'Praia', author: '', media: false })
  })
})
