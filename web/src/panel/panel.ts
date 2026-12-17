import type { PageSettings, SystemSnapshot } from '../deskweb/types'
import { t } from '../i18n/messages'

/** Grupos do Monitoramento, na ordem dos cartões. */
export const PANEL_GROUPS = ['cpu', 'memory', 'network', 'disk', 'power', 'gpu', 'system', 'activity', 'docker'] as const
export type PanelGroup = (typeof PANEL_GROUPS)[number]
export const DEFAULT_PANEL_GROUPS: PanelGroup[] = ['cpu', 'memory', 'network', 'disk', 'power', 'system']

export const GROUP_TITLES: Record<PanelGroup, string> = {
  cpu: 'CPU', memory: 'Memória', network: 'Rede', disk: 'Disco',
  power: 'Energia', gpu: 'GPU', system: 'Sistema', activity: 'Uso', docker: 'Docker',
}

/** Título do cartão no idioma da página. */
export function groupTitle(group: PanelGroup): string {
  return t(GROUP_TITLES[group])
}

/** As mesmas cores do app (MetricGroup.tint). */
export const GROUP_TINTS: Record<PanelGroup, string> = {
  cpu: '#0a84ff', memory: '#bf5af2', network: '#30d1bf', disk: '#ff9f0a',
  power: '#34d64a', gpu: '#ff375f', system: '#99999e', activity: '#ffd60a', docker: '#5e5ce6',
}

export type PanelLayout = 'grid' | 'column'

export interface PanelOptions {
  groups: PanelGroup[]
  layout: PanelLayout
  clock: boolean
  charts: boolean
  alerts: boolean
}

/** "network,cpu,x,cpu" → ['cpu', 'network']: sem repetidos, sem desconhecidos, na ordem dos cartões. */
export function parseGroups(value: string | string[] | null | undefined): PanelGroup[] {
  const names = Array.isArray(value) ? value : (value ?? '').split(',')
  const wanted = new Set(names.map((name) => name.trim()))
  return PANEL_GROUPS.filter((group) => wanted.has(group))
}

const flag = (value: string | null): boolean | undefined =>
  value === '1' ? true : value === '0' ? false : undefined

/** `?template=panel` na URL força o painel (para testar fora do app). */
export function isPanel(search: string, settings?: Partial<PageSettings>): boolean {
  const forced = new URLSearchParams(search).get('template')
  return (forced ?? settings?.template) === 'panel'
}

/** Ajustes do app, com `?groups=`, `layout=`, `clock=`, `charts=` e `alerts=` na URL por cima, para testar. */
export function resolvePanelOptions(search: string, settings?: Partial<PageSettings>): PanelOptions {
  const params = new URLSearchParams(search)
  const groups = params.get('groups')
  const layout = params.get('layout') ?? settings?.panelLayout
  return {
    groups: groups != null ? parseGroups(groups)
      : settings?.panelGroups != null ? parseGroups(settings.panelGroups) : [...DEFAULT_PANEL_GROUPS],
    layout: layout === 'column' ? 'column' : 'grid',
    clock: flag(params.get('clock')) ?? settings?.panelClock ?? true,
    charts: flag(params.get('charts')) ?? settings?.panelCharts ?? true,
    alerts: flag(params.get('alerts')) ?? settings?.panelAlerts ?? true,
  }
}

// ——— Histórico do último minuto ———

export const HISTORY_MS = 60_000

export interface Sample {
  t: number
  cpu?: number
  memory?: number
  down?: number
  up?: number
  read?: number
  write?: number
  gpu?: number
  /** CPU somada dos containers (%; 100 = um núcleo) */
  docker?: number
}

export function sampleOf(snapshot: SystemSnapshot, t: number): Sample {
  const { cpu, memory, network, disk, gpu, docker } = snapshot
  return {
    t,
    cpu: cpu?.usage,
    memory: memory && memory.total > 0 ? (memory.used / memory.total) * 100 : undefined,
    down: network?.download,
    up: network?.upload,
    read: disk?.read,
    write: disk?.write,
    gpu: gpu?.usage,
    docker: docker?.available ? docker.cpu : undefined,
  }
}

/** Acrescenta a leitura e descarta as mais velhas que a janela. */
export function pushSample(history: Sample[], sample: Sample, windowMs = HISTORY_MS): Sample[] {
  return [...history, sample].filter((s) => sample.t - s.t <= windowMs)
}

/** Valores de um campo, sem as leituras em que ele faltou. */
export function series(history: Sample[], key: Exclude<keyof Sample, 't'>): number[] {
  return history.map((s) => s[key]).filter((v): v is number => typeof v === 'number' && Number.isFinite(v))
}

/** Caminho SVG da linha (0..width × 0..height, alto = valor grande). Vazio com menos de 2 pontos. */
export function sparkPath(values: number[], width: number, height: number, max?: number): string {
  if (values.length < 2) return ''
  const top = Math.max(max ?? Math.max(...values), 1e-9)
  const step = width / (values.length - 1)
  return values
    .map((v, i) => {
      const y = height - (Math.min(Math.max(v, 0), top) / top) * height
      return `${i === 0 ? 'M' : 'L'}${(i * step).toFixed(1)} ${y.toFixed(1)}`
    })
    .join(' ')
}

// ——— Alertas ———

export const CPU_ALERT = 85
export const CPU_ALERT_MS = 60_000
export const BATTERY_ALERT = 20

/** Desde quando a CPU está acima do limite (null se não está). */
export function cpuHighSince(previous: number | null, usage: number | undefined, t: number): number | null {
  if (usage == null || usage <= CPU_ALERT) return null
  return previous ?? t
}

export type PanelAlerts = Partial<Record<PanelGroup, string>>

export function alertsFor(snapshot: SystemSnapshot, cpuSince: number | null, now: number): PanelAlerts {
  const alerts: PanelAlerts = {}
  if (cpuSince != null && now - cpuSince >= CPU_ALERT_MS) {
    alerts.cpu = t('Alta há {n} min', { n: Math.max(1, Math.floor((now - cpuSince) / 60_000)) })
  }
  const pressure = snapshot.memory?.pressure
  if (pressure === 'warning') alerts.memory = t('Sob pressão')
  if (pressure === 'critical') alerts.memory = t('Pressão crítica')
  const power = snapshot.power
  if (power?.hasBattery && power.percent != null && power.percent < BATTERY_ALERT && !power.pluggedIn) {
    alerts.power = t('Bateria fraca')
  }
  const docker = snapshot.docker
  if (docker?.available && docker.unhealthy > 0) {
    alerts.docker = t('{n} com falha', { n: docker.unhealthy })
  }
  return alerts
}

/** Sinal do Wi-Fi em 0 a 4 barras, pelo RSSI (dBm). */
export function wifiBars(rssi: number | undefined): number {
  if (rssi == null) return 0
  if (rssi >= -55) return 4
  if (rssi >= -67) return 3
  if (rssi >= -75) return 2
  if (rssi >= -85) return 1
  return 0
}
