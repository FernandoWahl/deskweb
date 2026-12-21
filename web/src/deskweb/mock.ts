import { MockPlayer, mockAgents, mockCalendar, mockInbox, mockIss, mockReminders, mockWeather, type MockContextOptions } from './mockContext'
import type { DeskwebAPI, DockerContainer, DockerMetrics, SystemSnapshot } from './types'

/** Um player só para a página: trocar a simulação (Mac sob carga, música) não volta a faixa para o começo. */
let player: MockPlayer | null = null

const GB = 1024 ** 3
const MB = 1024 ** 2

function wave(base: number, spread: number): number {
  return Math.max(0, Math.min(100, base + (Math.random() - 0.5) * spread))
}

function container(name: string, image: string, project: string, extra: Partial<DockerContainer> = {}): DockerContainer {
  return {
    id: name.padEnd(12, '0').slice(0, 12), name, image, project,
    state: 'running', status: 'Up 3 hours (healthy)', health: 'healthy',
    created: Math.floor(Date.now() / 1000) - 10_800, ports: [],
    ...extra,
  }
}

/** `alert` simula um container com healthcheck falhando. */
function mockDocker(alert: boolean): DockerMetrics {
  const containers = [
    container('web', 'nginx:1.27', 'loja', { ports: ['8080:80/tcp'], cpu: wave(4, 6), memory: 24 * MB, memoryLimit: 8 * GB }),
    container('api', 'node:22-alpine', 'loja', {
      ports: ['3000:3000/tcp'], cpu: wave(18, 20), memory: 310 * MB, memoryLimit: 8 * GB,
      ...(alert ? { status: 'Up 3 hours (unhealthy)', health: 'unhealthy' } : {}),
    }),
    container('db', 'postgres:18', 'loja', { ports: ['5432:5432/tcp'], cpu: wave(3, 4), memory: 180 * MB, memoryLimit: 8 * GB }),
    container('cache', 'redis:7', 'loja', { cpu: wave(1, 2), memory: 12 * MB, memoryLimit: 8 * GB }),
    container('job-antigo', 'python:3.13', '', { state: 'exited', status: 'Exited (0) 2 days ago', health: undefined }),
  ].map((c) => (c.project ? c : { ...c, project: undefined }))
  const running = containers.filter((c) => c.state === 'running')
  return {
    available: true, version: '29.1.3', engine: 'Docker Desktop',
    total: containers.length, running: running.length, paused: 0, stopped: containers.length - running.length,
    unhealthy: containers.filter((c) => c.health === 'unhealthy').length,
    images: 12, volumes: 5, cpus: 10, memoryTotal: 8 * GB,
    cpu: running.reduce((sum, c) => sum + (c.cpu ?? 0), 0),
    memory: running.reduce((sum, c) => sum + (c.memory ?? 0), 0),
    storage: {
      images: 9 * GB, containers: 120 * MB, volumes: 2 * GB, buildCache: 4 * GB,
      total: 9 * GB + 120 * MB + 2 * GB + 4 * GB, reclaimable: 6 * GB,
    },
    containers,
  }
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
    docker: mockDocker(alert),
    updatedAt: new Date().toISOString(),
  }
}

/**
 * Imita a ponte do DeskWeb no navegador comum (só em `npm run dev`): cria `window.deskweb` com um contexto
 * inventado (clima com previsão de 7 dias, agenda, lembretes, caixa de entrada e, se pedido, música e agentes)
 * e dispara `deskweb:system` a cada `interval` ms. Devolve a função que para a simulação.
 */
export function installMock(win: Window = window, interval = 2000, alert = false, extras: MockContextOptions = {}): () => void {
  const api: DeskwebAPI = {
    version: 'mock',
    screen: { id: 'MOCK-SCREEN', name: 'Navegador', index: 1 },
    space: { index: 1, id: 1, count: 1, fullscreen: false },
    interactive: true,
    settings: {
      opacity: 1, widgetOpacity: 1, clock: true, seconds: true, date: true, context: true,
      template: 'sky', city: 'São Paulo', latitude: -23.5505, longitude: -46.6333,
      info: true, infoBottom: 90, skyContext: false, skyClock: true, skyDate: true, skyPlace: true, landscape: 'mountains',
      sunPath: true, weather: false, weatherEffects: true, weatherInfo: true,
      panelGroups: ['cpu', 'memory', 'network', 'disk', 'power', 'system'], panelLayout: 'grid',
      panelClock: true, panelCharts: true, panelAlerts: true,
    },
    system: mockSnapshot(alert),
    weather: mockWeather(),
    calendar: mockCalendar(),
    reminders: mockReminders(),
    inbox: mockInbox(),
    agents: extras.agents ? mockAgents() : [],
    nowPlaying: null,
    iss: mockIss(),
  }
  if (extras.music) {
    player ??= new MockPlayer()
    api.nowPlaying = player.snapshot()
    api.media = (action, position) => {
      const ok = player!.command(action, position)
      if (ok) changed()
      return ok
    }
  }
  win.deskweb = api
  /** Manda o contexto de novo, como o app faz quando algo muda. */
  const changed = () => {
    if (player && extras.music) api.nowPlaying = player.snapshot()
    win.dispatchEvent(new CustomEvent('deskweb:change', { detail: api }))
  }

  const timer = win.setInterval(() => {
    api.system = mockSnapshot(alert)
    win.dispatchEvent(new CustomEvent('deskweb:system', { detail: api.system }))
    // A faixa acabou e o player passou para a próxima: avisa a página.
    if (player && extras.music && player.snapshot().title !== api.nowPlaying?.title) changed()
  }, interval)
  return () => win.clearInterval(timer)
}
