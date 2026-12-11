// @vitest-environment happy-dom
// Widgets da galeria que usam a rede: guardam a última resposta, mostram na hora ao remontar
// e tentam de novo depois de uma falha, em vez de ficar em "Buscando…".
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')

function load(file: string) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  return { component: new Function('Vue', result.code)(Vue), manifest: result.manifest }
}

async function mount(file: string) {
  const { component, manifest } = load(file)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size: { cols: 4, rows: 2, width: 500, height: 240 },
      options: defaultOptions(manifest),
      system: {},
      context: { settings: { latitude: -23.55, longitude: -46.63, city: 'São Paulo' } },
      format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  await flush()
  return { el, app }
}

async function flush() {
  for (let i = 0; i < 5; i++) await Promise.resolve()
  await new Promise((r) => setTimeout(r, 0))
}

function hoje(offset = 0) {
  const d = new Date()
  d.setDate(d.getDate() + offset)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

const previsao = {
  daily: {
    time: [0, 1, 2, 3, 4, 5, 6].map((i) => hoje(i)),
    weather_code: [61, 95, 3, 0, 2, 80, 61],
    temperature_2m_max: [29, 27, 30, 31, 31, 28, 26],
    temperature_2m_min: [20, 20, 20, 20, 21, 19, 18],
    precipitation_probability_max: [100, 90, 10, 0, 5, 60, 70],
  },
}

describe('widgets da galeria com rede', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => vi.unstubAllGlobals())

  it('a previsão guarda a resposta e, ao remontar, mostra na hora sem buscar de novo', async () => {
    const fetch = vi.fn(async () => new Response(JSON.stringify(previsao)))
    vi.stubGlobal('fetch', fetch)
    const first = await mount('previsao.widget.vue')
    expect(first.el.textContent).toContain('29°')
    expect(fetch).toHaveBeenCalledTimes(1)
    first.app.unmount()

    const second = await mount('previsao.widget.vue')
    expect(second.el.textContent).toContain('29°')
    expect(second.el.textContent).not.toContain('Buscando')
    expect(fetch).toHaveBeenCalledTimes(1)
    second.app.unmount()
  })

  it('a previsão sem rede avisa e não fica em "Buscando"', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new TypeError('offline') }))
    const { el, app } = await mount('previsao.widget.vue')
    expect(el.textContent).toContain('Tentando de novo em 5 minutos')
    app.unmount()
  })

  it('a previsão guardada vencida aparece enquanto busca a nova', async () => {
    localStorage.setItem('deskweb.previsao.-23.55,-46.63', JSON.stringify({ em: Date.now() - 4 * 3600 * 1000, dias: [
      { dia: hoje(0), codigo: 0, max: 33, min: 22, chuva: 0 }, { dia: hoje(1), codigo: 0, max: 33, min: 22, chuva: 0 },
      { dia: hoje(2), codigo: 0, max: 33, min: 22, chuva: 0 },
    ] }))
    let responder: (r: Response) => void = () => {}
    vi.stubGlobal('fetch', vi.fn(() => new Promise<Response>((resolve) => { responder = resolve })))
    const { el, app } = await mount('previsao.widget.vue')
    expect(el.textContent).toContain('33°')
    responder(new Response(JSON.stringify(previsao)))
    await flush()
    expect(el.textContent).toContain('29°')
    app.unmount()
  })

  it('a cotação guarda a resposta e não busca de novo ao remontar', async () => {
    const fetch = vi.fn(async () => new Response(JSON.stringify({
      USDBRL: { code: 'USD', bid: '5.74', pctChange: '-0.08' }, EURBRL: { code: 'EUR', bid: '6.18', pctChange: '0.12' },
    })))
    vi.stubGlobal('fetch', fetch)
    const first = await mount('cotacao.widget.vue')
    expect(first.el.textContent).toContain('Dólar')
    first.app.unmount()
    const second = await mount('cotacao.widget.vue')
    expect(second.el.textContent).toContain('Dólar')
    expect(fetch).toHaveBeenCalledTimes(1)
    second.app.unmount()
  })
})
