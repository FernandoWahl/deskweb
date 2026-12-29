// Formato de `window.deskweb`, espelhando o app (DeskWebCore: DeskContext, PageSettings, SystemMetrics).
// Campos opcionais do Swift que estão vazios não vêm no JSON: por isso o `?`.

export interface DeskScreen {
  /** UUID estável do monitor */
  id: string
  /** Nome exibido pelo macOS */
  name: string
  /** 1 = tela principal */
  index: number
}

export interface DeskSpace {
  /** "Mesa N" (Mission Control no Mac, área de trabalho virtual no Windows); ausente em app em tela cheia */
  index?: number
  id?: number
  /** Total de mesas desta tela */
  count?: number
  fullscreen: boolean
}

export interface PageSettings {
  opacity: number
  /** Opacidade só da camada de widgets (0.2 a 1); ausente em versões antigas do app (= 1). */
  widgetOpacity?: number
  /** Relógio clássico */
  clock: boolean
  seconds: boolean
  date: boolean
  context: boolean
  /** Template da página padrão */
  template: 'sky' | 'classic' | 'panel' | string
  /** Céu ao vivo */
  city: string
  latitude: number
  longitude: number
  info: boolean
  /** Distância da faixa de informações até a borda inferior (px) */
  infoBottom: number
  skyContext: boolean
  /** Céu: hora, data e cidade no alto */
  skyClock?: boolean
  skyDate?: boolean
  skyPlace?: boolean
  /** Paisagem do Céu ao vivo (mountains, hills, dunes, sea, city, forest, lake, field, station, glacier). */
  landscape: string
  /** Pontilhado do caminho do sol. */
  sunPath: boolean
  /** Clima ao vivo ligado (o app busca na Open-Meteo e manda em `weather`). */
  weather: boolean
  /** Chuva, nuvens, neve etc. na cena. */
  weatherEffects: boolean
  /** Item "Tempo" na faixa de informações. */
  weatherInfo: boolean
  /** Painel do Mac: cartões exibidos (cpu, memory, network, disk, power, gpu, system, activity). */
  panelGroups?: string[]
  /** grid ou column */
  panelLayout?: string
  panelClock?: boolean
  panelCharts?: boolean
  panelAlerts?: boolean
  /** Papel de parede da Galeria (*.wallpaper.vue) ativo na página padrão. */
  wallpaperId?: string
  /** Valores escolhidos nas opções do papel de parede ativo. */
  wallpaperOptions?: Record<string, unknown>
}

/** Tempo atual (Open-Meteo), buscado pelo app. */
export interface WeatherSnapshot {
  /** °C */
  temperature: number
  apparent?: number
  /** Código WMO: 0 limpo, 3 nublado, 61 chuva fraca, 95 tempestade... */
  code: number
  /** km/h */
  windSpeed: number
  windGusts: number
  isDay: boolean
  /** Choveu na última hora ou duas e parou. */
  rainRecently: boolean
  /** ISO 8601 */
  updatedAt: string
  /** Previsão hora a hora, da hora em curso até 7 dias à frente (168 horas). */
  hourly?: WeatherHour[] | null
  /** Previsão dos próximos 7 dias, começando por hoje. */
  daily?: WeatherDay[] | null
}

/** Uma hora da previsão. Campo que a Open-Meteo não mandou vem nulo. */
export interface WeatherHour {
  /** Hora local, "aaaa-mm-ddThh:mm" */
  time: string
  /** °C */
  temperature?: number | null
  apparent?: number | null
  /** Código WMO */
  code?: number | null
  /** Chance de chuva, % */
  precipitationProbability?: number | null
  /** mm */
  precipitation?: number | null
  /** km/h */
  windSpeed?: number | null
  isDay?: boolean | null
}

/** Um dia da previsão. */
export interface WeatherDay {
  /** Data local, "aaaa-mm-dd" */
  date: string
  code?: number | null
  /** Máxima e mínima, °C */
  max?: number | null
  min?: number | null
  /** Maior chance de chuva do dia, % */
  precipitationProbability?: number | null
  /** Chuva somada no dia, mm */
  precipitation?: number | null
  /** Hora local, "aaaa-mm-ddThh:mm" */
  sunrise?: string | null
  sunset?: string | null
}

export interface CPUMetrics {
  usage: number
  /** Só no Mac */
  user?: number
  /** Só no Mac */
  system?: number
  cores: number[]
  /** Carga média de 1, 5 e 15 min. Só no Mac */
  load?: number[]
  count: number
  performanceCores?: number
  efficiencyCores?: number
  /** Só no Mac */
  thermal?: 'nominal' | 'fair' | 'serious' | 'critical' | string
}

export interface MemoryMetrics {
  total: number
  used: number
  /** Só no Mac, como `wired`, `compressed` e `pressure` */
  app?: number
  wired?: number
  compressed?: number
  free: number
  pressure?: 'normal' | 'warning' | 'critical' | string
  swapTotal: number
  swapUsed: number
}

export interface WiFiMetrics {
  rssi: number
  /** Só no Mac */
  noise?: number
  txRate: number
}

export interface NetworkMetrics {
  online: boolean
  type: 'wifi' | 'ethernet' | 'cellular' | 'other' | 'none' | string
  expensive: boolean
  constrained: boolean
  vpn: boolean
  localIP?: string
  /** bytes/s */
  download: number
  upload: number
  /** bytes desde o boot */
  totalDownload: number
  totalUpload: number
  wifi?: WiFiMetrics
}

export interface VolumeMetrics {
  name: string
  path: string
  total: number
  free: number
}

export interface DiskMetrics {
  total: number
  free: number
  used: number
  /** bytes/s */
  read: number
  write: number
  volumes: VolumeMetrics[]
}

export interface PowerMetrics {
  hasBattery: boolean
  percent?: number
  charging: boolean
  pluggedIn: boolean
  /** minutos */
  timeRemaining?: number
  lowPowerMode: boolean
}

export interface GPUMetrics {
  usage?: number
}

export interface SystemInfoMetrics {
  hostname: string
  osVersion: string
  model: string
  chip: string
  /** segundos */
  uptime: number
  /** ISO 8601 */
  bootTime: string
  appearance: 'dark' | 'light' | string
}

export interface ActivityMetrics {
  frontApp?: string
  frontAppId?: string
  /** segundos sem teclado/mouse */
  idle: number
  volume?: number
  muted?: boolean
}

/** Espaço do Docker em disco (bytes), como no `docker system df`. */
export interface DockerStorage {
  images: number
  containers: number
  volumes: number
  buildCache: number
  total: number
  /** O que um prune poderia liberar */
  reclaimable: number
}

export interface DockerContainer {
  /** 12 primeiros caracteres */
  id: string
  name: string
  image: string
  state: 'running' | 'paused' | 'exited' | 'created' | 'restarting' | 'removing' | 'dead' | string
  /** Texto do Docker, ex.: "Up 2 hours (healthy)" */
  status: string
  health?: 'healthy' | 'unhealthy' | 'starting' | string
  /** Projeto do Docker Compose */
  project?: string
  /** Unix, segundos */
  created: number
  /** Publicadas, ex.: "8080:80/tcp" */
  ports: string[]
  /** Só nos rodando. % (100 = um núcleo) */
  cpu?: number
  memory?: number
  memoryLimit?: number
  networkRx?: number
  networkTx?: number
  blockRead?: number
  blockWrite?: number
  pids?: number
}

/** Docker Engine local. Com o Docker parado, `available` é false e os números ficam zerados. */
export interface DockerMetrics {
  available: boolean
  version?: string
  /** Docker Desktop, OrbStack… */
  engine?: string
  total: number
  running: number
  paused: number
  stopped: number
  unhealthy: number
  images: number
  /** Vem com a leitura de espaço (a cada 5 min) */
  volumes?: number
  /** Núcleos e memória da VM do Docker */
  cpus?: number
  memoryTotal?: number
  /** CPU somada dos containers rodando, % (100 = um núcleo) */
  cpu: number
  /** Memória somada dos containers rodando (bytes) */
  memory: number
  storage?: DockerStorage
  /** Rodando primeiro */
  containers: DockerContainer[]
}

/** Grupos desligados nos Ajustes não vêm. */
export interface SystemSnapshot {
  cpu?: CPUMetrics
  memory?: MemoryMetrics
  network?: NetworkMetrics
  disk?: DiskMetrics
  power?: PowerMetrics
  gpu?: GPUMetrics
  system?: SystemInfoMetrics
  activity?: ActivityMetrics
  docker?: DockerMetrics
  updatedAt?: string
}

/** Um widget colocado na tela, em quadros. */
export interface WidgetPlacement {
  /** Id da instância */
  id: string
  /** Qual widget (clock, cpu...) */
  widget: string
  x: number
  y: number
  w: number
  h: number
  /** Valores escolhidos em "Opções…" (widgets de arquivo) */
  options?: Record<string, WidgetOptionValue>
}

export type WidgetOptionValue = string | number | boolean

/** Widget de arquivo (.widget.vue) já compilado pelo app. */
export interface WidgetPageDefinition {
  name: string
  /** Corpo de função `(Vue) => componente`; ausente quando o arquivo tem erro */
  code?: string
  css?: string
  min: { w: number; h: number }
  max: { w: number; h: number }
  defaults: Record<string, WidgetOptionValue>
  /** "Linha 18: ..." */
  error?: string
  /** O que abre ao clicar no widget: link ou `app:<id do app>` (0.29) */
  open?: string
}

/** Grade da tela, em px CSS: ocupa a área útil inteira; quadros de altura `cell` e largura `cellWidth` (quase quadrados). */
export interface WidgetGrid {
  columns: number
  rows: number
  cell: number
  /** Largura do quadro; ausente (app antigo) = `cell`. */
  cellWidth?: number
  /** Espaço entre colunas (esticado para fechar a largura) e entre linhas */
  gapX: number
  gapY: number
  originX: number
  originY: number
  /** Quadros dos ícones da mesa (canto superior direito) */
  reserved?: WidgetPlacement
}

export interface WidgetLayer {
  grid: WidgetGrid
  items: WidgetPlacement[]
  /** Modo "Editar widgets" */
  editing: boolean
  /** Widgets de arquivo usados nesta tela, por id (`user:...`, `example:...`) */
  definitions?: Record<string, WidgetPageDefinition>
  /** Atalhos de app, pasta e arquivo (`deskweb.app`, `deskweb.folder`, `deskweb.file`), pelo id da instância (0.29) */
  shortcuts?: Record<string, ShortcutTile>
  /** Widget arrastado de outra tela sobre esta: onde cai se for solto agora; sem `spot`, não há espaço (0.35) */
  incoming?: { spot?: WidgetPlacement | null } | null
}

/** Atalho na mesa: o app manda o nome e o ícone do Finder; um clique pede para o app abrir. */
export interface ShortcutTile {
  kind: 'app' | 'folder' | 'file'
  name: string
  /** `data:image/png;base64,...`; ausente se o caminho não existe mais */
  icon?: string
  missing: boolean
}

/** Idioma e formatos escolhidos no app (Ajustes › Idioma e formatos), já resolvidos. */
export interface DeskFormat {
  /** BCP 47 para Intl: "pt-BR", "en-US"... */
  locale: string
  /** Idioma dos textos: "pt" ou "en" */
  language: string
  /** "h23" (24 h) ou "h12" */
  hourCycle: string
  /** "celsius" ou "fahrenheit" */
  temperatureUnit: string
  /** "kmh" ou "mph" */
  windUnit: string
  /** auto, short, medium, long ou iso */
  dateStyle: string
  /** 1 = domingo, 2 = segunda */
  firstWeekday: number
}

/** Estado de uma sessão de agente de IA (Ajustes › Agentes). */
export type AgentState = 'working' | 'waiting' | 'done' | 'error' | 'idle'

export interface AgentSession {
  /** "<fonte>:<id da sessão>" */
  id: string
  /** "claude", "codex" ou o nome mandado no formato próprio */
  source: string
  /** Nome da pasta do projeto, ou o apelido que a pessoa deu */
  project: string
  cwd?: string
  state: AgentState
  /** O que está fazendo: pedido, ferramenta, mensagem de espera ou de erro */
  detail?: string
  /** Desde quando está no estado atual (ms desde 1970) */
  since: number
  /** Último evento (ms desde 1970) */
  updated: number
  /** Id do app em que o agente roda (com.googlecode.iterm2), quando o script dos hooks manda */
  app?: string
  /** Sessão do iTerm; `deskweb.openAgent(id)` abre a aba dela (0.35.1) */
  terminal?: string
  /** Silenciada: não chega aos widgets */
  muted?: boolean
  /** Nome da pasta, quando `project` é o apelido (0.35.1) */
  folder?: string
  /** Projeto fixado: vem logo depois de quem espera você (0.35.1) */
  pinned?: boolean
  /** Subagentes trabalhando agora (0.35.1) */
  subagents?: number
  /** Lista de tarefas da sessão (0.35.1) */
  tasks?: { done: number; total: number }
}

export interface InboxCard {
  id: string
  title: string
  text?: string
  level: 'info' | 'ok' | 'warning' | 'error'
  source?: string
  /** SF Symbol opcional */
  icon?: string
  created: number
  updated: number
  /** Quando some sozinho (ms desde 1970); ausente = fica */
  expires?: number
  /** Link aberto ao clicar no card (0.29) */
  url?: string
  /** Respostas para a pessoa escolher: `deskweb.answer(id, texto)` (0.35.1) */
  buttons?: string[]
  /** O botão em que a pessoa clicou (0.35.1) */
  answer?: string
  /** Andamento, de 0 a 100 (0.35.1) */
  progress?: number
}

/** Papel de parede da Galeria (*.wallpaper.vue) já compilado pelo app. */
export interface WallpaperPageDefinition {
  id: string
  name: string
  /** Corpo de função `(Vue, __deskweb__) => componente`; ausente quando o arquivo tem erro. */
  code?: string
  css?: string
  /** Opções resolvidas (valores escolhidos + padrões do manifesto). */
  options: Record<string, unknown>
  error?: string
}

/** "off", "pending" (esperando a permissão do macOS), "denied" ou "granted". */
export type AgendaAccess = 'off' | 'pending' | 'denied' | 'granted'

export interface CalendarEvent {
  id: string
  title: string
  /** ms desde 1970 */
  start: number
  end: number
  allDay: boolean
  /** false nos eventos marcados como "livre" */
  busy: boolean
  calendar: string
  color?: string
  location?: string
  /** Link da chamada (Meet, Zoom, Teams...) achado no evento (0.29) */
  meeting?: string
}

/** `context.calendar`: as listas só vêm com `granted`. */
export interface CalendarFeed {
  access: AgendaAccess
  events?: CalendarEvent[]
}

export interface ReminderItem {
  id: string
  title: string
  /** Prazo em ms, ou null */
  due: number | null
  /** O prazo tem hora */
  dueTime: boolean
  /** Como no macOS: 0 sem, 1–4 alta, 5 média, 6–9 baixa */
  priority: number
  list: string
  color?: string
}

/** `context.reminders`: as listas só vêm com `granted`. */
export interface RemindersFeed {
  access: AgendaAccess
  items?: ReminderItem[]
}

export type DeskPlatform = 'macos' | 'windows'

export interface DeskContext {
  /** Sistema em que o app roda. Versões antigas (só Mac) não mandam. */
  platform?: DeskPlatform
  screen: DeskScreen
  space?: DeskSpace
  interactive: boolean
  settings: PageSettings
  /** Só com o clima ligado e já buscado; null quando não há. */
  weather?: WeatherSnapshot | null
  /** Camada de widgets (só na página padrão); null quando não há. */
  widgets?: WidgetLayer | null
  /** Idioma e formatos (versões antigas do app não mandam) */
  format?: DeskFormat
  /** Movimento reduzido pedido em Ajustes › Energia (sempre ou só na bateria). Versões antigas não mandam. */
  reducedMotion?: boolean
  /** Em reunião, com o perfil pedindo "Menos movimento" (Ajustes › Perfis › Durante reuniões). Versões antigas não mandam. */
  calm?: boolean
  /** Sessões dos agentes de IA, quem espera você primeiro. Vazio com a conexão local desligada; versões antigas não mandam. */
  agents?: AgentSession[]
  /** Cards da caixa de entrada (webhook e MCP), mais recentes primeiro. Versões antigas não mandam. */
  inbox?: InboxCard[]
  /** Eventos dos calendários do Mac (Ajustes › Monitoramento › Calendários). null fora da página padrão; versões antigas não mandam. */
  calendar?: CalendarFeed | null
  /** Lembretes por fazer (Ajustes › Monitoramento › Lembretes). null fora da página padrão; versões antigas não mandam. */
  reminders?: RemindersFeed | null
  /** Papel de parede da Galeria compilado para a página padrão; null quando nenhum está ativo/instalado. */
  wallpaper?: WallpaperPageDefinition | null
  /** Endereço de cada conta de Ajustes › Contas, por id, sem a chave. Só na página padrão; versões antigas não mandam. */
  accounts?: Record<string, string> | null
  /** Música ou vídeo tocando (Ajustes › Monitoramento › Tocando agora). null desligado, sem nada tocando ou fora da página padrão. */
  nowPlaying?: NowPlaying | null
  /** Perfis e as trocas deles. Só na página padrão, com a regra da agenda. */
  profiles?: ProfileFeed | null
  /** Órbita da ISS (TLE do Celestrak) para os Céus mostrarem as passagens; null sem rede ou fora dos Céus. */
  iss?: { name: string; line1: string; line2: string; fetched: string } | null
}

/**
 * O que está tocando no Mac, de qualquer app. A posição não chega a cada segundo: calcule com
 * `nowPlayingPosition(np)` (ou `elapsed + (Date.now() - elapsedAt) / 1000 * rate` enquanto `playing`).
 */
export interface NowPlaying {
  app?: { name: string; bundleId?: string | null } | null
  title?: string | null
  artist?: string | null
  album?: string | null
  /** Dedução pelo app e pelo formato da capa: o macOS não diz. */
  kind: 'music' | 'video'
  playing: boolean
  /** 1 tocando, 0 em pausa. */
  rate: number
  /** Segundos; ausente em transmissão ao vivo. */
  duration?: number | null
  /** Posição em segundos no momento `elapsedAt`. */
  elapsed?: number | null
  /** Milissegundos desde 1970, como `Date.now()`. */
  elapsedAt?: number | null
  /** `data:image/jpeg;base64,...`, até 320 px. */
  artwork?: string | null
  artworkWidth?: number | null
  artworkHeight?: number | null
}

/** Por que um perfil vale: escolha da pessoa, rede Wi-Fi, regra de horário, fora das regras ou reunião. */
export type ProfileReasonKind = 'manual' | 'wifi' | 'rule' | 'fallback' | 'meeting'

/** A partir de `at` (ms), vale `profile`. */
export interface ProfileStep {
  at: number
  profile: string
  kind: ProfileReasonKind
}

/** Perfis, por que o atual vale e as próximas trocas. Horas em milissegundos. */
export interface ProfileFeed {
  list: {
    id: string
    name: string
    symbol: string
    color: string
    /** Widgets do perfil nesta tela; ausente quando ele não mostra widgets nela (site ou nada). */
    widgets?: string[]
  }[]
  /** O que vale nesta tela (ou mesa). */
  current: string
  /** O que as telas sem perfil fixo seguem. */
  active: string
  /** Perfil fixo na tela ou na mesa; ausente quando segue o ativo. */
  fixed?: 'screen' | 'desk'
  /** Dá para fixar um perfil só nesta mesa (Mac). */
  desks: boolean
  /** As regras de Wi-Fi e horário estão ligadas. */
  automatic: boolean
  /** A escolha da pessoa está valendo por cima das regras, e até quando. */
  chosen: boolean
  chosenUntil?: number
  reason: {
    kind: ProfileReasonKind
    ssid?: string
    until?: number
    /** Da regra de horário: minutos desde 00:00 e dias (1 = domingo … 7 = sábado). */
    start?: number
    end?: number
    weekdays?: number[]
  }
  /** Trocas desde que o app abriu, da mais antiga para a mais nova. */
  history: (ProfileStep & { from: string })[]
  /** Próximas trocas, até 8 dias. */
  next: ProfileStep[]
  /** O dia de hoje pelas regras, desde 00:00. */
  day: ProfileStep[]
}

/** `deskweb.profile`: `switch` troca, `resume` volta às regras, `follow` solta o perfil fixo e `settings` abre os Ajustes. */
export type ProfileAction = 'switch' | 'resume' | 'follow' | 'settings'

/** `deskweb.media`: comandos para o que está tocando. `seek` leva a posição em segundos. */
export type MediaAction = 'play' | 'pause' | 'toggle' | 'next' | 'previous' | 'seek'

export interface DeskwebAPI extends DeskContext {
  version: string
  system: SystemSnapshot
  /** Controla o que está tocando; false fora do DeskWeb. Versões antigas não têm. */
  media?: (action: MediaAction, position?: number) => boolean
  /** `widget` leva este widget para o perfil de destino. false fora do DeskWeb. Desde a 0.35. */
  profile?: (action: ProfileAction, options?: { id?: string; where?: 'all' | 'screen' | 'desk'; widget?: string }) => boolean
}

declare global {
  interface Window {
    deskweb?: DeskwebAPI
    /** Canal da página para o app (WKScriptMessageHandler "deskweb"). */
    webkit?: { messageHandlers?: { deskweb?: { postMessage: (message: unknown) => void } } }
  }
  interface WindowEventMap {
    'deskweb:change': CustomEvent<DeskwebAPI>
    'deskweb:system': CustomEvent<SystemSnapshot>
  }
}
