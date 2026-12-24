// Tela Parâmetros: o que cada página recebe. As linhas de ParamCatalog.swift que o Windows envia, com exemplos dele; o
// teste confere com a lista do Mac e com o endereço real (contract/fixtures/url-windows.json).
export interface Param {
  /** Caminho em `window.deskweb`. */
  path: string
  /** Nome no endereço; sem ele, só no JavaScript. */
  url?: string
  example: string
  detail: string
}

export interface ParamSection {
  title: string
  icon: string
  /** Grupo do Monitoramento. */
  group?: string
  params: Param[]
}

const icon = (code: number) => String.fromCharCode(code)

export const SECTIONS: ParamSection[] = [
  {
    title: 'Tela',
    icon: icon(0xe7f4),
    params: [
      { path: 'screen.id', url: 'deskweb_screen', example: 'DEL40F1#5&2a3b…', detail: 'Identificador do monitor nesta porta' },
      { path: 'screen.name', url: 'deskweb_screen_name', example: 'DELL P2419H', detail: 'Nome do monitor' },
      { path: 'screen.index', url: 'deskweb_screen_index', example: '2', detail: 'Ordem da tela (1 = principal)' },
      { path: 'interactive', example: 'false', detail: 'Modo interação ligado' },
    ],
  },
  {
    title: 'Página padrão',
    icon: icon(0xe91b),
    params: [
      { path: 'settings.opacity', url: 'deskweb_opacity', example: '0.85', detail: 'Opacidade da janela (0.2 a 1)' },
      { path: 'settings.widgetOpacity', url: 'deskweb_widget_opacity', example: '0.8', detail: 'Opacidade só dos widgets (0.2 a 1)' },
      { path: 'settings.clock', url: 'deskweb_clock', example: '1', detail: 'Relógio ligado (1) ou não (0)' },
      { path: 'settings.seconds', url: 'deskweb_seconds', example: '0', detail: 'Mostrar segundos' },
      { path: 'settings.date', url: 'deskweb_date', example: '1', detail: 'Mostrar data' },
      { path: 'settings.context', url: 'deskweb_context', example: '1', detail: 'Relógio clássico: mostrar tela e mesa' },
      { path: 'settings.template', url: 'deskweb_template', example: 'sky', detail: 'Template da página padrão: sky (Céu ao vivo), classic ou panel (Painel do Mac)' },
      { path: 'settings.city', url: 'deskweb_city', example: 'São Paulo', detail: 'Céu: nome da cidade' },
      { path: 'settings.latitude', url: 'deskweb_lat', example: '-23.5505', detail: 'Céu: latitude' },
      { path: 'settings.longitude', url: 'deskweb_lon', example: '-46.6333', detail: 'Céu: longitude' },
      { path: 'settings.info', url: 'deskweb_info', example: '1', detail: 'Céu: faixa de informações (nascer, pôr, lua)' },
      { path: 'settings.infoBottom', url: 'deskweb_info_bottom', example: '90', detail: 'Céu: distância da faixa até a borda inferior (pt)' },
      { path: 'settings.skyContext', url: 'deskweb_sky_context', example: '0', detail: 'Céu: mostrar tela e mesa' },
      { path: 'settings.skyClock', url: 'deskweb_sky_clock', example: '1', detail: 'Céu: hora no alto (1 ou 0)' },
      { path: 'settings.skyDate', url: 'deskweb_sky_date', example: '1', detail: 'Céu: data no alto (1 ou 0)' },
      { path: 'settings.skyPlace', url: 'deskweb_sky_place', example: '1', detail: 'Céu: cidade no alto (1 ou 0)' },
      { path: 'settings.landscape', url: 'deskweb_landscape', example: 'mountains', detail: 'Céu: paisagem (mountains, hills, dunes, sea, city, forest, lake, field, station)' },
      { path: 'settings.sunPath', url: 'deskweb_sun_path', example: '1', detail: 'Céu: pontilhado do caminho do sol (1 ou 0)' },
      { path: 'settings.weather', url: 'deskweb_weather', example: '0', detail: 'Céu: clima ao vivo ligado (1 ou 0)' },
      { path: 'settings.weatherEffects', url: 'deskweb_weather_effects', example: '1', detail: 'Céu: chuva, nuvens e neve na cena (1 ou 0)' },
      { path: 'settings.weatherInfo', url: 'deskweb_weather_info', example: '1', detail: 'Céu: item Tempo na faixa de informações (1 ou 0)' },
      { path: 'settings.panelGroups', url: 'deskweb_panel_groups', example: 'cpu,memory,network', detail: 'Painel: cartões exibidos (grupos do Monitoramento)' },
      { path: 'settings.panelLayout', url: 'deskweb_panel_layout', example: 'grid', detail: 'Painel: disposição (grid ou column)' },
      { path: 'settings.panelClock', url: 'deskweb_panel_clock', example: '1', detail: 'Painel: relógio e data (1 ou 0)' },
      { path: 'settings.panelCharts', url: 'deskweb_panel_charts', example: '1', detail: 'Painel: gráficos do último minuto (1 ou 0)' },
      { path: 'settings.panelAlerts', url: 'deskweb_panel_alerts', example: '1', detail: 'Painel: alertas (1 ou 0)' },
    ],
  },
  {
    title: 'Idioma e formatos',
    icon: icon(0xe774),
    params: [
      { path: 'format.locale', url: 'deskweb_locale', example: 'pt-BR', detail: 'Idioma e região para formatar datas e números (Intl)' },
      { path: 'format.language', url: 'deskweb_lang', example: 'pt', detail: 'Idioma dos textos: pt, en ou es' },
      { path: 'format.hourCycle', url: 'deskweb_hour', example: 'h23 · 24', detail: 'Relógio de 24 h (h23, na URL 24) ou 12 h (h12, na URL 12)' },
      { path: 'format.temperatureUnit', url: 'deskweb_temp', example: 'celsius · c', detail: 'Temperatura: celsius ou fahrenheit (na URL c ou f)' },
      { path: 'format.windUnit', example: 'kmh', detail: 'Vento: kmh ou mph (acompanha a temperatura)' },
      { path: 'format.dateStyle', url: 'deskweb_date_style', example: 'auto', detail: 'Estilo da data: auto, short, medium, long ou iso' },
      { path: 'format.firstWeekday', url: 'deskweb_week_start', example: '1', detail: 'Primeiro dia da semana (1 = domingo, 2 = segunda)' },
    ],
  },
  {
    title: 'CPU',
    icon: icon(0xe950),
    group: 'cpu',
    params: [
      { path: 'system.cpu.usage', url: 'deskweb_cpu_usage', example: '23.5', detail: 'Uso total (%)' },
      { path: 'system.cpu.cores', url: 'deskweb_cpu_cores', example: '30.5,16.5', detail: 'Uso por núcleo (%)' },
      { path: 'system.cpu.count', url: 'deskweb_cpu_count', example: '12', detail: 'Núcleos' },
    ],
  },
  {
    title: 'Memória',
    icon: icon(0xe964),
    group: 'memory',
    params: [
      { path: 'system.memory.total', url: 'deskweb_memory_total', example: '17179869184', detail: 'Total (bytes)' },
      { path: 'system.memory.used', url: 'deskweb_memory_used', example: '11811160064', detail: 'Usada (bytes)' },
      { path: 'system.memory.free', url: 'deskweb_memory_free', example: '536870912', detail: 'Livre (bytes)' },
      { path: 'system.memory.swapTotal', url: 'deskweb_memory_swap_total', example: '2147483648', detail: 'Swap total (bytes)' },
      { path: 'system.memory.swapUsed', url: 'deskweb_memory_swap_used', example: '1073741824', detail: 'Swap usado (bytes)' },
    ],
  },
  {
    title: 'Rede',
    icon: icon(0xe839),
    group: 'network',
    params: [
      { path: 'system.network.online', url: 'deskweb_network_online', example: '1', detail: 'Conectado à internet' },
      { path: 'system.network.type', url: 'deskweb_network_type', example: 'wifi', detail: 'Conexão: wifi, ethernet, cellular, other, none' },
      { path: 'system.network.expensive', url: 'deskweb_network_expensive', example: '0', detail: 'Rede de dados limitados (ex.: celular roteado)' },
      { path: 'system.network.constrained', url: 'deskweb_network_constrained', example: '0', detail: 'Modo de dados baixos' },
      { path: 'system.network.vpn', url: 'deskweb_network_vpn', example: '0', detail: 'VPN ativa (detectada pelas interfaces)' },
      { path: 'system.network.localIP', url: 'deskweb_network_local_ip', example: '192.168.0.10', detail: 'IP local (IPv4)' },
      { path: 'system.network.download', url: 'deskweb_network_download', example: '1250000', detail: 'Download (bytes/s)' },
      { path: 'system.network.upload', url: 'deskweb_network_upload', example: '84000', detail: 'Upload (bytes/s)' },
      { path: 'system.network.totalDownload', url: 'deskweb_network_total_download', example: '9876543210', detail: 'Recebido desde o boot (bytes)' },
      { path: 'system.network.totalUpload', url: 'deskweb_network_total_upload', example: '123456789', detail: 'Enviado desde o boot (bytes)' },
    ],
  },
  {
    title: 'Disco',
    icon: icon(0xeda2),
    group: 'disk',
    params: [
      { path: 'system.disk.total', url: 'deskweb_disk_total', example: '994662584320', detail: 'Volume de inicialização: total (bytes)' },
      { path: 'system.disk.free', url: 'deskweb_disk_free', example: '412316860416', detail: 'Volume de inicialização: livre (bytes)' },
      { path: 'system.disk.used', url: 'deskweb_disk_used', example: '582345723904', detail: 'Volume de inicialização: usado (bytes)' },
      { path: 'system.disk.read', url: 'deskweb_disk_read', example: '5242880', detail: 'Leitura (bytes/s)' },
      { path: 'system.disk.write', url: 'deskweb_disk_write', example: '1048576', detail: 'Escrita (bytes/s)' },
      { path: 'system.disk.volumes', example: '[{ name, path, total, free }]', detail: 'Volumes locais montados' },
    ],
  },
  {
    title: 'Energia',
    icon: icon(0xe945),
    group: 'power',
    params: [
      { path: 'system.power.hasBattery', url: 'deskweb_power_has_battery', example: '1', detail: 'Tem bateria' },
      { path: 'system.power.percent', url: 'deskweb_power_percent', example: '76', detail: 'Carga (%)' },
      { path: 'system.power.charging', url: 'deskweb_power_charging', example: '0', detail: 'Carregando' },
      { path: 'system.power.pluggedIn', url: 'deskweb_power_plugged_in', example: '1', detail: 'Na tomada' },
      { path: 'system.power.timeRemaining', url: 'deskweb_power_time_remaining', example: '214', detail: 'Minutos até esvaziar (ou até carregar)' },
      { path: 'system.power.lowPowerMode', url: 'deskweb_power_low_power_mode', example: '0', detail: 'Economia de bateria ligada' },
    ],
  },
  {
    title: 'Sistema',
    icon: icon(0xe770),
    group: 'system',
    params: [
      { path: 'system.system.hostname', url: 'deskweb_system_hostname', example: 'PC-DA-SALA', detail: 'Nome do computador' },
      { path: 'system.system.osVersion', url: 'deskweb_system_os_version', example: 'Windows 11 25H2', detail: 'Versão do Windows' },
      { path: 'system.system.model', url: 'deskweb_system_model', example: 'Inspiron 15', detail: 'Modelo do computador' },
      { path: 'system.system.chip', url: 'deskweb_system_chip', example: 'Intel Core i7-1255U', detail: 'Processador' },
      { path: 'system.system.uptime', url: 'deskweb_system_uptime', example: '86400', detail: 'Tempo ligado (segundos)' },
      { path: 'system.system.bootTime', url: 'deskweb_system_boot_time', example: '2026-12-09T21:00:00Z', detail: 'Hora do boot (ISO 8601)' },
      { path: 'system.system.appearance', url: 'deskweb_system_appearance', example: 'dark', detail: 'Aparência: dark ou light' },
    ],
  },
]
