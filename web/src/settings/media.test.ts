import { createApp, h, nextTick, reactive } from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import OptionField from './OptionField.vue'

const item = (path: string, extra = {}) => ({ path, name: path.split('/').at(-1), url: `x:${path}`, video: path.endsWith('.mp4'), folder: false, count: 0, missing: false, ...extra })
const known: Record<string, object> = { '/fotos': item('/fotos', { folder: true, count: 12 }), '/sumiu.jpg': item('/sumiu.jpg', { missing: true }) }

let close = () => {}
afterEach(() => {
  close()
  vi.unstubAllGlobals()
})

async function open(paths: string[], chosen: string[] = []) {
  const invoke = vi.fn(async (command: string, args: { paths?: string[] }) => (command === 'choose_media' ? chosen : args.paths!.map((p) => known[p] ?? item(p))))
  vi.stubGlobal('__TAURI__', { core: { invoke } })
  const state = reactive({ value: paths })
  const root = document.body.appendChild(document.createElement('div'))
  const def = { type: 'media' as const, label: 'Fotos', default: [] }
  const app = createApp({ render: () => h(OptionField, { def, value: state.value, onChange: (value: unknown) => (state.value = value as string[]) }) })
  app.mount(root)
  close = () => (app.unmount(), root.remove())
  await vi.waitFor(() => expect(invoke).toHaveBeenCalledWith('read_media', { paths }))
  await nextTick()
  return { root, state, invoke }
}

describe('campo de fotos e vídeos', () => {
  it('mostra miniaturas, vídeos, pastas e o que sumiu', async () => {
    const { root } = await open(['/a.jpg', '/b.mp4', '/fotos', '/sumiu.jpg'])
    expect(root.querySelector('img')!.getAttribute('src')).toBe('x:/a.jpg')
    expect(root.querySelector('video')!.muted).toBe(true)
    expect(root.textContent).toContain('fotos · 12')
    expect(root.textContent).toContain('Não encontrado')
  })

  it('soma os arquivos soltos e os escolhidos, sem repetir, e tira da lista', async () => {
    const { root, state, invoke } = await open(['/a.jpg'], ['/c.png'])
    window.dispatchEvent(new CustomEvent('deskweb:media', { detail: ['/a.jpg', '/b.mp4'] }))
    expect(state.value).toEqual(['/a.jpg', '/b.mp4'])
    await nextTick()
    root.querySelector('button')!.click()
    await vi.waitFor(() => expect(state.value).toEqual(['/a.jpg', '/b.mp4', '/c.png']))
    expect(invoke).toHaveBeenCalledWith('choose_media', { folder: false })
    root.querySelector<HTMLButtonElement>('li button')!.click()
    expect(state.value).toEqual(['/b.mp4', '/c.png'])
  })
})
