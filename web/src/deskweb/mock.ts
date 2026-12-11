import type { DeskwebAPI, SystemSnapshot } from './types'

const GB = 1024 ** 3

function wave(base: number, spread: number): number {
  return Math.max(0, Math.min(100, base + (Math.random() - 0.5) * spread))
}

/** `alert` simula CPU alta, memória sob pressão e bateria fraca fora da tomada. */
export function mockSnapshot(alert = false): SystemSnapshot {
  const usage = alert ? wave(93, 8) : wave(30, 30)
  return {
    cpu: {
      usage,
      user: usage * 0.7,
      system: usage * 0.3,
      cores: Array.from({ length: 10 }, () => wave(usage, 40)),
      load: [2.1, 2.4, 2.6],
      count: 10,
      performanceCores: 4,
      efficiencyCores: 6,
      thermal: 'nominal',
    },
    memory: {
      total: 24 * GB, used: 15 * GB, app: 9 * GB, wired: 3 * GB, compressed: 3 * GB, free: 9 * GB,
      pressure: alert ? 'warning' : 'normal', swapTotal: 2 * GB, swapUsed: 0.5 * GB,
    },
    network: {
      online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.0.10',
      download: Math.random() * 2_000_000, upload: Math.random() * 300_000,
      totalDownload: 12 * GB, totalUpload: 2 * GB,
      wifi: { rssi: -50, noise: -92, txRate: 864 },
    },
    disk: {
      total: 994 * GB, free: 400 * GB, used: 594 * GB,
      read: Math.random() * 5_000_000, write: Math.random() * 2_000_000,
      volumes: [{ name: 'Macintosh HD', path: '/', total: 994 * GB, free: 400 * GB }],
    },
    power: alert
      ? { hasBattery: true, percent: 14, charging: false, pluggedIn: false, timeRemaining: 38, lowPowerMode: true }
      : { hasBattery: true, percent: 80, charging: false, pluggedIn: true, lowPowerMode: false },
    gpu: { usage: wave(20, 20) },
    system: {
      hostname: 'Mac', osVersion: '26.0', model: 'Mac16,1', chip: 'Apple M4',
      uptime: 86_400, bootTime: new Date(Date.now() - 86_400_000).toISOString(), appearance: 'dark',
    },
    activity: { frontApp: 'Safari', frontAppId: 'com.apple.Safari', idle: 3, volume: 50, muted: false },
    updatedAt: new Date().toISOString(),
  }
}

/**
 * Imita a ponte do DeskWeb no navegador comum (só em `npm run dev`): cria `window.deskweb`
 * e dispara `deskweb:system` a cada `interval` ms. Devolve a função que para a simulação.
 */
export function installMock(win: Window = window, interval = 2000, alert = false): () => void {
  const api: DeskwebAPI = {
    version: 'mock',
    screen: { id: 'MOCK-SCREEN', name: 'Navegador', index: 1 },
    space: { index: 1, id: 1, count: 1, fullscreen: false },
    interactive: true,
    settings: {
      opacity: 1, clock: true, seconds: true, date: true, context: true,
      template: 'sky', city: 'São Paulo', latitude: -23.5505, longitude: -46.6333,
      info: true, infoBottom: 90, skyContext: false, skyClock: true, skyDate: true, skyPlace: true, landscape: 'mountains',
      sunPath: true, weather: false, weatherEffects: true, weatherInfo: true,
      panelGroups: ['cpu', 'memory', 'network', 'disk', 'power', 'system'], panelLayout: 'grid',
      panelClock: true, panelCharts: true, panelAlerts: true,
    },
    system: mockSnapshot(alert),
  }
  win.deskweb = api

  const timer = win.setInterval(() => {
    api.system = mockSnapshot(alert)
    win.dispatchEvent(new CustomEvent('deskweb:system', { detail: api.system }))
  }, interval)
  return () => win.clearInterval(timer)
}
