// Contexto falso para o Lab e o `npm run dev`: clima com previsão de 7 dias, agenda, lembretes, caixa de entrada,
// agentes e um player de música que responde a `deskweb.media` como o app. Tudo inventado.
import type {
  AgentSession,
  CalendarFeed,
  InboxCard,
  MediaAction,
  NowPlaying,
  RemindersFeed,
  WeatherDay,
  WeatherHour,
  WeatherSnapshot,
} from './types'

const MIN = 60_000

const pad = (n: number) => String(n).padStart(2, '0')
/** Data local como o Open-Meteo manda: `2026-12-18` e `2026-12-18T13:00`. */
export const localDay = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
const localHour = (d: Date) => `${localDay(d)}T${pad(d.getHours())}:00`

/** Um tempo por dia: aberto, chuva, pancadas, nublado, limpo, poucas nuvens, trovoada. */
const DAY_CODES = [2, 61, 80, 3, 0, 1, 95] as const
const DAY_RAIN = [10, 80, 60, 20, 0, 5, 70] as const

/** Previsão de 7 dias por hora (de hoje 0h em diante) e por dia; o "agora" é a hora cheia atual. */
export function mockWeather(now = new Date()): WeatherSnapshot {
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  const hourly: WeatherHour[] = []
  const daily: WeatherDay[] = []
  for (let day = 0; day < 7; day++) {
    const date = new Date(start.getFullYear(), start.getMonth(), start.getDate() + day)
    const base = 21 + ((day * 3) % 5) - 2
    const code = DAY_CODES[day] ?? 2
    const rain = DAY_RAIN[day] ?? 0
    for (let h = 0; h < 24; h++) {
      const time = new Date(date.getFullYear(), date.getMonth(), date.getDate(), h)
      const temperature = Math.round(base + 5 * Math.sin(((h - 9) / 24) * 2 * Math.PI))
      // A chuva do dia cai à tarde; de manhã fica só o céu do dia.
      const wet = rain >= 50 && h >= 13 && h <= 19
      hourly.push({
        time: localHour(time),
        temperature,
        apparent: temperature + 1,
        code: wet ? code : code === 95 || code >= 61 ? 3 : code,
        precipitationProbability: wet ? rain : Math.round(rain / 4),
        precipitation: wet ? 1.4 : 0,
        windSpeed: 8 + ((h * 7 + day * 5) % 14),
        isDay: h >= 6 && h < 19,
      })
    }
    const temps = hourly.slice(-24).map((h) => h.temperature as number)
    daily.push({
      date: localDay(date),
      code,
      max: Math.max(...temps),
      min: Math.min(...temps),
      precipitationProbability: rain,
      precipitation: rain >= 50 ? 8.4 : 0,
      sunrise: `${localDay(date)}T05:35`,
      sunset: `${localDay(date)}T19:02`,
    })
  }
  const current = hourly[now.getHours()] ?? (hourly[0] as WeatherHour)
  return {
    temperature: current.temperature as number,
    apparent: current.apparent as number,
    code: current.code as number,
    windSpeed: current.windSpeed as number,
    windGusts: (current.windSpeed as number) + 8,
    isDay: current.isDay === true,
    rainRecently: false,
    updatedAt: localHour(now),
    hourly,
    daily,
  }
}

function at(now: Date, days: number, h: number, m = 0): number {
  return new Date(now.getFullYear(), now.getMonth(), now.getDate() + days, h, m).getTime()
}

export function mockCalendar(now = new Date()): CalendarFeed {
  return {
    access: 'granted',
    events: [
      { id: 'e1', title: 'Daily do time', start: at(now, 0, 9, 30), end: at(now, 0, 9, 45), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7', location: 'Sala Lua' },
      { id: 'e2', title: 'Revisão do design', start: at(now, 0, 14), end: at(now, 0, 15), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7' },
      { id: 'e3', title: 'Academia', start: at(now, 0, 19), end: at(now, 0, 20), allDay: false, busy: true, calendar: 'Pessoal', color: '#3fbf7f' },
      { id: 'e4', title: 'Aniversário da Ana', start: at(now, 1, 0), end: at(now, 2, 0), allDay: true, busy: false, calendar: 'Pessoal', color: '#e8a33c' },
      { id: 'e5', title: 'Planejamento da sprint', start: at(now, 1, 10), end: at(now, 1, 11, 30), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7', location: 'Sala Sol' },
    ],
  }
}

export function mockReminders(now = new Date()): RemindersFeed {
  return {
    access: 'granted',
    items: [
      { id: 'r1', title: 'Pagar a conta de luz', due: at(now, 0, 18), dueTime: true, priority: 1, list: 'Casa', color: '#e85d5d' },
      { id: 'r2', title: 'Responder o orçamento', due: at(now, 0, 0), dueTime: false, priority: 5, list: 'Trabalho', color: '#4f8df7' },
      { id: 'r3', title: 'Comprar café', due: at(now, 1, 0), dueTime: false, priority: 0, list: 'Compras', color: '#e8a33c' },
    ],
  }
}

export function mockInbox(now = Date.now()): InboxCard[] {
  return [
    { id: 'i1', title: 'Deploy concluído', text: 'Versão 2.4.0 em produção.', level: 'ok', source: 'CI', icon: 'checkmark.circle', created: now - 5 * MIN, updated: now - 5 * MIN },
    { id: 'i2', title: 'Fila atrasada', text: '312 mensagens esperando há 10 min.', level: 'warning', source: 'Monitor', icon: 'exclamationmark.triangle', created: now - 18 * MIN, updated: now - 12 * MIN },
  ]
}

export function mockAgents(now = Date.now()): AgentSession[] {
  return [
    { id: 'claude:1', source: 'claude', project: 'loja', state: 'waiting', detail: 'Posso rodar os testes?', since: now - 2 * MIN, updated: now - 2 * MIN },
    { id: 'codex:2', source: 'codex', project: 'api', state: 'working', detail: 'Editando src/pedidos.ts', since: now - 6 * MIN, updated: now - 20_000, pinned: true, subagents: 2, tasks: { done: 3, total: 7 } },
    { id: 'claude:3', source: 'claude', project: 'site', state: 'done', detail: 'Pronto: página de preços', since: now - 25 * MIN, updated: now - 25 * MIN },
  ]
}

/** Capa desenhada aqui (degradê com um sol), uma cor por faixa. */
function cover(from: string, to: string): string {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 320"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${from}"/><stop offset="1" stop-color="${to}"/></linearGradient></defs><rect width="320" height="320" fill="url(#g)"/><circle cx="200" cy="130" r="70" fill="#ffd27a" opacity="0.85"/><path d="M0 250 Q80 200 160 240 T320 220 V320 H0Z" fill="#1d1640" opacity="0.8"/></svg>`
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
}

const TRACKS = [
  { title: 'Luz de Fim de Tarde', artist: 'Os Exemplares', album: 'Horizonte', duration: 232, from: '#ff7a59', to: '#3b2a7a' },
  { title: 'Estrada de Terra', artist: 'Banda Fictícia', album: 'Interior', duration: 198, from: '#4fb3a9', to: '#1d3557' },
  { title: 'Chuva no Telhado', artist: 'Quarteto Inventado', album: 'Estações', duration: 265, from: '#9b8cff', to: '#2b2d42' },
] as const

/** Player de mentira: guarda faixa, posição e estado, e responde a `deskweb.media` como o app. */
export class MockPlayer {
  private track = 0
  private elapsed = 30
  private elapsedAt = Date.now()
  private playing = true

  private get current(): (typeof TRACKS)[number] {
    return TRACKS[this.track] ?? TRACKS[0]
  }

  constructor(private readonly clock: () => number = Date.now) {
    this.elapsedAt = clock()
  }

  /** Posição agora, em segundos; ao passar do fim, segue para a próxima faixa. */
  position(): number {
    const pos = this.playing ? this.elapsed + (this.clock() - this.elapsedAt) / 1000 : this.elapsed
    const duration = this.current.duration
    if (pos < duration) return pos
    this.skip(1)
    return 0
  }

  snapshot(): NowPlaying {
    const pos = this.position()
    const t = this.current
    return {
      app: { name: 'Música', bundleId: 'com.apple.Music' },
      title: t.title,
      artist: t.artist,
      album: t.album,
      kind: 'music',
      playing: this.playing,
      rate: this.playing ? 1 : 0,
      duration: t.duration,
      elapsed: pos,
      elapsedAt: this.clock(),
      artwork: cover(t.from, t.to),
      artworkWidth: 320,
      artworkHeight: 320,
    }
  }

  command(action: MediaAction, position?: number): boolean {
    const pos = this.position()
    switch (action) {
      case 'play':
        this.setPlaying(true, pos)
        break
      case 'pause':
        this.setPlaying(false, pos)
        break
      case 'toggle':
        this.setPlaying(!this.playing, pos)
        break
      case 'next':
        this.skip(1)
        break
      case 'previous':
        // Como o Música: no começo da faixa volta uma; depois de 3 s, volta ao começo.
        if (pos > 3) this.seek(0)
        else this.skip(-1)
        break
      case 'seek':
        if (typeof position !== 'number' || !Number.isFinite(position)) return false
        this.seek(Math.max(0, Math.min(position, this.current.duration - 1)))
        break
      default:
        return false
    }
    return true
  }

  private setPlaying(playing: boolean, pos: number) {
    this.playing = playing
    this.seek(pos)
  }

  private seek(pos: number) {
    this.elapsed = pos
    this.elapsedAt = this.clock()
  }

  private skip(step: number) {
    this.track = (this.track + step + TRACKS.length) % TRACKS.length
    this.seek(0)
  }
}

/** O que o Lab simula além das métricas do Mac. */
export interface MockContextOptions {
  /** Algo tocando (o player responde a `deskweb.media`). */
  music?: boolean
  /** Agentes de IA na mesa (um esperando, um trabalhando, um pronto). */
  agents?: boolean
}

/**
 * Órbita da ISS para o Lab: a TLE real de 18/12/2026, marcada como buscada agora (com o tempo a posição
 * prevista se afasta da real, mas as passagens continuam com a cara certa).
 */
export function mockIss(now = new Date()) {
  return {
    name: 'ISS (ZARYA)',
    line1: '1 25544U 98067A   26352.22342163  .00003658  00000+0  72265-4 0  9998',
    line2: '2 25544  51.6314 109.2370 0006957 140.9633 219.1859 15.49913420600286',
    fetched: now.toISOString(),
  }
}
