import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { compileWidget } from './compile'

const file = 'ar-e-chuva.widget.vue'
const result = compileWidget(readFileSync(join(__dirname, '../../../gallery', file), 'utf8'), file)
const component = new Function('Vue', (result as { code: string }).code)(Vue)
const AIR = { current: { us_aqi: 122 } }
const sky = (uv: number, ...precipitation: (number | null)[]) => ({ current: { uv_index: uv }, minutely_15: { precipitation } })

let close = () => {}
beforeEach(() => localStorage.clear())
afterEach(() => (close(), vi.unstubAllGlobals()))

async function mount(air: unknown, weather: unknown) {
  const fetch = vi.fn(async (url: string) => {
    const body = url.includes('air-quality') ? air : weather
    if (!body) throw new Error('sem rede')
    return { ok: true, json: async () => body }
  })
  vi.stubGlobal('fetch', fetch)
  const root = document.createElement('div')
  const props = { size: { cols: 3, rows: 2 }, options: {}, format: { locale: 'pt-BR' }, context: { settings: { latitude: -23.5505, longitude: -46.6333 } } }
  const app = Vue.createApp({ render: () => Vue.h(component, props) })
  app.mount(root)
  close = () => app.unmount()
  await vi.waitFor(() => expect(root.textContent).not.toContain('Buscando'))
  return { fetch, text: root.textContent! }
}

it('classifica o ar e o UV e diz quando a chuva começa', async () => {
  const { fetch, text } = await mount(AIR, sky(7.6, 3, 0, 0, 0.4, 1.1))
  for (const part of ['122', 'Ruim p/ sensíveis', '8', 'Muito alto', '1,5 mm', 'Em 30 min']) expect(text).toContain(part)
  // A coordenada vai arredondada: o lugar exato não sai do computador.
  expect(fetch.mock.calls[0]![0]).toContain('latitude=-23.55&longitude=-46.63&')
})

it('a chuva que já passou não conta, e zero não é falta de dado', async () => {
  const { text } = await mount({ current: { us_aqi: 0 } }, sky(0, 5, 0, 0, 0, 0))
  expect(text).toContain('Sem chuva')
  expect(text).toContain('Bom')
  expect(text).not.toContain('Sem dado')
})

it('mostra "Sem dado" onde o serviço não cobre, sem perder o resto', async () => {
  const { text } = await mount({ current: { us_aqi: null } }, sky(1, 0, 0, null, 0, 0))
  expect(text.match(/Sem dado/g)).toHaveLength(2)
  expect(text).toContain('Baixo')
})

it('com um serviço fora, mostra o outro e não guarda a metade', async () => {
  const { text } = await mount(null, sky(1, 0, 0.2, 0, 0, 0))
  expect(text).toContain('Agora')
  expect(localStorage.length).toBe(0)
  close()
  expect((await mount(null, null)).text).toContain('Sem conexão')
})
