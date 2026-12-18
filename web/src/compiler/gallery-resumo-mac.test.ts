// @vitest-environment happy-dom
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const FILE = 'resumo-do-mac.widget.vue'
const GIB = 1024 ** 3
const montados: Vue.App[] = []

afterEach(() => {
  montados.splice(0).forEach((app) => app.unmount())
  document.body.innerHTML = ''
})

function mount(system: Record<string, unknown>, options: Record<string, unknown> = {}, size = { cols: 2, rows: 2, width: 250, height: 250 }) {
  const result = compileWidget(readFileSync(join(GALLERY, FILE), 'utf8'), FILE)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () =>
      Vue.h(component, {
        size,
        options: { ...defaultOptions(result.manifest), ...options },
        system,
        context: null,
        format: createFormatter(DEFAULT_FORMAT),
      }),
  })
  app.mount(el)
  montados.push(app)
  return el
}

const completo = {
  cpu: { usage: 24, user: 16, system: 8, cores: [20, 28], load: [1, 1, 1], count: 8, thermal: 'nominal' },
  memory: { total: 16 * GIB, used: 12 * GIB, app: 8 * GIB, wired: 2.5 * GIB, compressed: 1.5 * GIB, free: 4 * GIB, pressure: 'normal', swapTotal: 0, swapUsed: 0 },
  power: { hasBattery: true, percent: 82, charging: false, pluggedIn: false, timeRemaining: 255, lowPowerMode: false },
  disk: { total: 500e9, free: 150e9, used: 350e9, read: 0, write: 0, volumes: [] },
}

describe('Resumo do Mac', () => {
  it('sem nenhum grupo ligado orienta abrir Monitoramento', () => {
    const el = mount({})
    expect(el.textContent).toContain('Ajustes › Monitoramento')
    expect(el.querySelector('.grade')).toBeNull()
  })

  it('mostra os quatro gráficos circulares com percentuais e detalhes', () => {
    const el = mount(completo)
    const celulas = [...el.querySelectorAll('.celula')]
    expect(celulas).toHaveLength(4)
    expect(celulas.map((c) => c.querySelector('.valor')?.textContent)).toEqual(['24%', '75%', '82%', '70%'])
    expect(celulas[0]!.textContent).toContain('CPU')
    expect(celulas[1]!.textContent).toContain('12/16 GB')
    expect(celulas[2]!.textContent).toContain('4h 15m')
    expect(celulas[3]!.textContent).toContain('150 GB livres')
    expect(el.querySelectorAll('circle.arco')).toHaveLength(4)
  })

  it('modo anéis concêntricos desenha os anéis e a legenda', () => {
    const el = mount(completo, { estilo: 'aneis' }, { cols: 3, rows: 2, width: 380, height: 250 })
    expect(el.querySelectorAll('circle.arco.anel-conc')).toHaveLength(4)
    const itens = [...el.querySelectorAll('.legenda li')]
    expect(itens).toHaveLength(4)
    expect(itens[1]!.textContent).toContain('12 de 16 GB')
    expect(itens[3]!.textContent).toContain('150 GB livres de 500 GB')
  })

  it('Mac de mesa sem bateria mostra AC ou esconde quando pedido', () => {
    const semBateria = { ...completo, power: { hasBattery: false, percent: null, charging: false, pluggedIn: true, timeRemaining: null, lowPowerMode: false } }
    const visivel = mount(semBateria)
    expect(visivel.querySelectorAll('.celula')).toHaveLength(4)
    expect(visivel.querySelectorAll('.valor')[2]?.textContent).toBe('AC')
    expect(visivel.textContent).toContain('Na tomada')

    const oculto = mount(semBateria, { ocultar_sem_bateria: true })
    expect(oculto.querySelectorAll('.celula')).toHaveLength(3)
    expect(oculto.textContent).not.toContain('Bateria')
  })

  it('destaca alertas em vermelho e marca grupos desligados como inativos', () => {
    const critico = mount({
      cpu: { ...completo.cpu, usage: 94 },
      memory: { ...completo.memory, pressure: 'critical' },
      power: { ...completo.power, percent: 15 },
      disk: { total: 500e9, free: 12e9, used: 488e9, read: 0, write: 0, volumes: [] },
    }, { alerta_disco: 20 })
    const cores = [...critico.querySelectorAll('circle.arco')].map((c) => c.getAttribute('stroke'))
    expect(cores).toEqual(['#ff6961', '#ff6961', '#ff6961', '#ff6961'])

    const parcial = mount({ cpu: completo.cpu })
    expect(parcial.querySelectorAll('.celula.inativo')).toHaveLength(3)
    expect([...parcial.querySelectorAll('.valor')].map((v) => v.textContent)).toEqual(['24%', '—', '—', '—'])
  })

  it('cada mostrador abre o app dele, sem passar o clique para o widget', () => {
    const openApp = vi.fn()
    vi.stubGlobal('deskweb', { openApp })
    const el = mount(completo)
    const fora = vi.fn()
    el.addEventListener('click', fora)
    const celulas = [...el.querySelectorAll('.celula')] as HTMLElement[]
    celulas.forEach((c) => c.click())
    expect(openApp.mock.calls.map((c) => c[0])).toEqual([
      'com.apple.ActivityMonitor', 'com.apple.ActivityMonitor', 'com.apple.Battery-Settings.extension', 'com.apple.DiskUtility',
    ])
    expect(fora).not.toHaveBeenCalled()
    vi.unstubAllGlobals()
  })
})
