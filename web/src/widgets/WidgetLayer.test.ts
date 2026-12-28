import { type App, createApp, h, nextTick } from 'vue'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import type { WidgetLayer as Layer, WidgetPlacement } from '../deskweb/types'
import { demoGrid } from './layout'
import WidgetLayer from './WidgetLayer.vue'

// Modo de edição: engrenagem só em quem tem opções, remover em dois cliques, Adicionar na barra.
// Quem abre a tela de Opções e o menu é o app: aqui só conferimos as mensagens.
const posted: unknown[] = []
const apps: App[] = []

beforeEach(() => {
  posted.length = 0
  ;(window as unknown as { webkit: unknown }).webkit = { messageHandlers: { deskweb: { postMessage: (m: unknown) => posted.push(m) } } }
})
afterEach(() => {
  apps.splice(0).forEach((app) => app.unmount()) // tira o ouvinte de teclado de cada camada
  delete (window as unknown as { webkit?: unknown }).webkit
  document.body.innerHTML = ''
})

const item = (id: string, widget: string, x: number): WidgetPlacement => ({ id, widget, x, y: 0, w: 2, h: 2 })
const definition = (defaults: Record<string, string>) => ({ name: 'x', min: { w: 1, h: 1 }, max: { w: 4, h: 4 }, defaults })

async function mount(editing: boolean, context: unknown = null, incoming: Layer['incoming'] = null) {
  const layer: Layer = {
    grid: demoGrid(1440, 900, undefined, 0),
    items: [item('a', 'com-opcoes', 0), item('b', 'sem-opcoes', 3)],
    editing,
    definitions: { 'com-opcoes': definition({ cidade: '' }), 'sem-opcoes': definition({}) },
    incoming,
  }
  const el = document.createElement('div')
  document.body.appendChild(el)
  const app = createApp({ render: () => h(WidgetLayer, { layer, system: null as never, context: context as never }) })
  app.mount(el)
  apps.push(app)
  await nextTick()
  return el
}

const widget = (el: HTMLElement, index: number) => el.querySelectorAll<HTMLElement>('.widget')[index]!

describe('camada de widgets no modo de edição', () => {
  it('fora do modo de edição não mostra botões', async () => {
    const el = await mount(false)
    expect(el.querySelector('.actions')).toBeNull()
    expect(el.querySelector('.toolbar')).toBeNull()
  })

  it('engrenagem só no widget com opções e pede ao app para abrir as opções dele', async () => {
    const el = await mount(true)
    const gear = widget(el, 0).querySelectorAll('.action')
    expect(gear).toHaveLength(2)
    expect(widget(el, 1).querySelectorAll('.action')).toHaveLength(1) // só remover
    ;(gear[0] as HTMLElement).click()
    expect(posted).toEqual([{ type: 'openOptions', id: 'a' }])
  })

  it('remover pede um segundo clique; Esc desarma', async () => {
    const el = await mount(true)
    const remove = () => widget(el, 1).querySelector<HTMLElement>('.action.remove')!
    remove().click()
    await nextTick()
    expect(remove().classList).toContain('armed')
    expect(posted).toEqual([])
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))
    await nextTick()
    expect(remove().classList).not.toContain('armed')
    expect(posted).toEqual([]) // o primeiro Esc só desarma, não sai do modo de edição
    remove().click()
    await nextTick()
    remove().click()
    await nextTick()
    expect(posted).toEqual([{ type: 'removeWidget', id: 'b' }])
    expect(el.querySelectorAll('.widget')).toHaveLength(1)
  })

  it('Adicionar widget pede o menu ao app', async () => {
    const el = await mount(true)
    const add = [...el.querySelectorAll<HTMLElement>('.toolbar button')].find((b) => b.classList.contains('secondary'))!
    add.click()
    expect(posted).toEqual([{ type: 'addWidget' }])
  })
})

describe('arrastar para outra tela', () => {
  const point = (el: HTMLElement, type: string, clientX: number, clientY = 100) =>
    el.dispatchEvent(Object.assign(new MouseEvent(type, { bubbles: true, button: 0, clientX, clientY }), { pointerId: 1 }))
  const types = () => posted.map((m) => (m as { type: string }).type)

  async function grab() {
    const el = await mount(true)
    const target = widget(el, 0)
    target.setPointerCapture = () => {}
    point(target, 'pointerdown', 60)
    return { el, target }
  }

  it('fora da página avisa o app, e soltar lá não muda a disposição daqui', async () => {
    const { el, target } = await grab()
    point(target, 'pointermove', window.innerWidth + 30)
    await nextTick()
    expect(posted).toEqual([{ type: 'carry', id: 'a', x: window.innerWidth + 30, y: 100, grabX: expect.any(Number), grabY: expect.any(Number) }])
    const { grabX, grabY } = posted[0] as { grabX: number; grabY: number }
    expect(grabX > 0 && grabX < 1 && grabY > 0 && grabY < 1).toBe(true)
    expect(target.classList).toContain('outside')
    expect(el.querySelector('.target')).toBeNull()
    point(target, 'pointerup', window.innerWidth + 30)
    expect(posted.slice(1)).toEqual([{ type: 'carryEnd', drop: true }])
  })

  it('voltar para a página, perder o ponteiro ou Esc desiste', async () => {
    const { target } = await grab()
    point(target, 'pointermove', -5)
    point(target, 'pointermove', 60)
    expect(posted[1]).toEqual({ type: 'carryEnd', drop: false })
    point(target, 'pointermove', -5)
    point(target, 'pointercancel', -5)
    expect(posted[3]).toEqual({ type: 'carryEnd', drop: false })
    point(target, 'pointerdown', 60)
    point(target, 'pointermove', -5)
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))
    expect(types().slice(-3)).toEqual(['carry', 'carryEnd', 'doneEditing'])
    expect(types()).not.toContain('layout')
  })

  it('a tela de destino mostra onde o widget cai, ou que não há espaço', async () => {
    const spot = item('z', 'de-outra-tela', 6)
    expect((await mount(true, null, { spot })).querySelectorAll('.target')).toHaveLength(1)
    const full = await mount(true, null, {})
    expect(full.querySelector('.target')).toBeNull()
    expect(full.querySelector('[role=status]')?.textContent).toBe('Sem espaço para este widget nesta tela')
  })
})

describe('previsão de 7 dias aberta', () => {
  afterEach(() => document.documentElement.classList.remove('deskweb-forecast-open'))

  it('o botão direito não abre o menu do widget escondido; no resto da mesa e fora da régua, sim', async () => {
    const el = await mount(false)
    widget(el, 0).getBoundingClientRect = () => new DOMRect(100, 100, 50, 50)
    const opens = (x: number) => window.dispatchEvent(new MouseEvent('contextmenu', { clientX: x, clientY: 120, cancelable: true }))
    expect(opens(120)).toBe(true)
    document.documentElement.classList.add('deskweb-forecast-open')
    expect(opens(120)).toBe(false)
    expect(opens(300)).toBe(true)
  })
})

describe('opacidade dos widgets', () => {
  const layerOpacity = (el: HTMLElement) => el.querySelector<HTMLElement>('.layer')!.style.getPropertyValue('--widget-opacity')

  it('usa settings.widgetOpacity, limitada de 0,2 a 1', async () => {
    expect(layerOpacity(await mount(false, { settings: { widgetOpacity: 0.5 } }))).toBe('0.5')
    expect(layerOpacity(await mount(false, { settings: { widgetOpacity: 0.05 } }))).toBe('0.2')
  })

  it('sem o ajuste (app antigo ou sem contexto) fica inteira', async () => {
    expect(layerOpacity(await mount(false, { settings: { opacity: 1 } }))).toBe('1')
    expect(layerOpacity(await mount(false))).toBe('1')
  })
})
