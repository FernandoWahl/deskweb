import { describe, expect, it } from 'vitest'
import {
  alertsFor, cpuHighSince, DEFAULT_PANEL_GROUPS, isPanel, parseGroups, pushSample,
  resolvePanelOptions, sampleOf, series, sparkPath, wifiBars,
} from './panel'

describe('opções do painel', () => {
  it('ordena e limpa os grupos', () => {
    expect(parseGroups('network,x,cpu,cpu')).toEqual(['cpu', 'network'])
    expect(parseGroups(['disk', 'memory'])).toEqual(['memory', 'disk'])
    expect(parseGroups('')).toEqual([])
    expect(parseGroups(undefined)).toEqual([])
  })

  it('usa os ajustes do app e o padrão quando faltam', () => {
    expect(resolvePanelOptions('', undefined)).toEqual({
      groups: DEFAULT_PANEL_GROUPS, layout: 'grid', clock: true, charts: true, alerts: true,
    })
    const settings = { panelGroups: ['gpu', 'cpu'], panelLayout: 'column', panelClock: false, panelCharts: false, panelAlerts: false }
    expect(resolvePanelOptions('', settings)).toEqual({
      groups: ['cpu', 'gpu'], layout: 'column', clock: false, charts: false, alerts: false,
    })
  })

  it('URL sobrepõe os ajustes', () => {
    const o = resolvePanelOptions('?groups=power&layout=grid&clock=1&alerts=0', { panelLayout: 'column', panelClock: false })
    expect(o).toMatchObject({ groups: ['power'], layout: 'grid', clock: true, alerts: false })
    expect(resolvePanelOptions('?groups=', {}).groups).toEqual([])
  })

  it('decide o template pela URL ou pelos ajustes', () => {
    expect(isPanel('', { template: 'panel' })).toBe(true)
    expect(isPanel('', { template: 'sky' })).toBe(false)
    expect(isPanel('?template=panel', { template: 'sky' })).toBe(true)
    expect(isPanel('?template=sky', { template: 'panel' })).toBe(false)
    expect(isPanel('', undefined)).toBe(false)
  })
})

describe('histórico', () => {
  it('guarda só o último minuto', () => {
    let h = pushSample([], { t: 0, cpu: 10 })
    h = pushSample(h, { t: 30_000, cpu: 20 })
    h = pushSample(h, { t: 61_000, cpu: 30 })
    expect(h.map((s) => s.cpu)).toEqual([20, 30])
  })

  it('tira a amostra do snapshot e ignora grupos ausentes', () => {
    const s = sampleOf({ cpu: { usage: 50 } as never, memory: { total: 200, used: 50 } as never }, 5)
    expect(s).toMatchObject({ t: 5, cpu: 50, memory: 25 })
    expect(s.down).toBeUndefined()
    expect(series([s, { t: 6 }, { t: 7, cpu: 70 }], 'cpu')).toEqual([50, 70])
  })

  it('desenha a linha', () => {
    expect(sparkPath([5], 100, 10)).toBe('')
    expect(sparkPath([0, 50, 100], 100, 10, 100)).toBe('M0.0 10.0 L50.0 5.0 L100.0 0.0')
    expect(sparkPath([0, 0], 10, 10)).toBe('M0.0 10.0 L10.0 10.0')
    expect(sparkPath([200], 10, 10)).toBe('')
    expect(sparkPath([0, 200], 10, 10, 100)).toBe('M0.0 10.0 L10.0 0.0')
  })
})

describe('alertas', () => {
  it('CPU alta só depois de 1 minuto seguido', () => {
    let since = cpuHighSince(null, 90, 0)
    expect(since).toBe(0)
    since = cpuHighSince(since, 95, 30_000)
    expect(alertsFor({}, since, 30_000).cpu).toBeUndefined()
    expect(alertsFor({}, since, 60_000).cpu).toBe('Alta há 1 min')
    expect(alertsFor({}, since, 150_000).cpu).toBe('Alta há 2 min')
    expect(cpuHighSince(since, 40, 160_000)).toBeNull()
    expect(cpuHighSince(since, undefined, 160_000)).toBeNull()
  })

  it('memória sob pressão e bateria fraca fora da tomada', () => {
    const power = { hasBattery: true, percent: 15, charging: false, pluggedIn: false, lowPowerMode: false }
    expect(alertsFor({ memory: { pressure: 'warning' } as never, power }, null, 0))
      .toEqual({ memory: 'Sob pressão', power: 'Bateria fraca' })
    expect(alertsFor({ memory: { pressure: 'critical' } as never }, null, 0).memory).toBe('Pressão crítica')
    expect(alertsFor({ power: { ...power, pluggedIn: true } }, null, 0)).toEqual({})
    expect(alertsFor({ power: { ...power, percent: 20 } }, null, 0)).toEqual({})
    expect(alertsFor({ power: { ...power, hasBattery: false } }, null, 0)).toEqual({})
  })

  it('Docker: containers com healthcheck falhando, só com o Docker respondendo', () => {
    const docker = {
      available: true, total: 3, running: 2, paused: 0, stopped: 1, unhealthy: 2, images: 4,
      cpu: 12, memory: 1, containers: [],
    }
    expect(alertsFor({ docker }, null, 0)).toEqual({ docker: '2 com falha' })
    expect(alertsFor({ docker: { ...docker, unhealthy: 0 } }, null, 0)).toEqual({})
    expect(alertsFor({ docker: { ...docker, available: false } }, null, 0)).toEqual({})
  })

  it('amostra do Docker só com ele respondendo', () => {
    const docker = { available: true, total: 1, running: 1, paused: 0, stopped: 0, unhealthy: 0, images: 1, cpu: 42, memory: 1, containers: [] }
    expect(sampleOf({ docker }, 1).docker).toBe(42)
    expect(sampleOf({ docker: { ...docker, available: false } }, 1).docker).toBeUndefined()
  })

  it('barras do Wi-Fi', () => {
    expect([-50, -60, -70, -80, -90, undefined].map(wifiBars)).toEqual([4, 3, 2, 1, 0, 0])
  })
})
