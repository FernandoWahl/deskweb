import Foundation

/// Documentação dos dados entregues à página. Fonte única para a tela Parâmetros (e testada contra a URL real).
public struct ParamDoc: Identifiable, Equatable {
    public let jsPath: String         // caminho no JavaScript, ex.: "system.cpu.usage"
    public let urlName: String?       // nome na URL; nil = só no JavaScript
    public let example: String
    public let detail: String

    public var id: String { jsPath }
}

public struct ParamSection: Identifiable {
    public let title: String
    public let symbol: String
    public let group: MetricGroup?
    public let params: [ParamDoc]

    public var id: String { title }

    public init(title: String.LocalizationValue, symbol: String, group: MetricGroup?, params: [ParamDoc]) {
        self.title = String(localized: title, bundle: .ui)
        self.symbol = symbol
        self.group = group
        self.params = params
    }
}

public enum ParamCatalog {
    private static func p(_ path: String, _ example: String, _ detail: String.LocalizationValue, url: Bool = true) -> ParamDoc {
        // "system.cpu.performanceCores" -> "deskweb_cpu_performance_cores"; "screen.id" -> "deskweb_screen"
        let parts = path.split(separator: ".").map(String.init)
        let body = parts.first == "system" ? Array(parts.dropFirst()) : parts
        let name = "deskweb_" + body.map(QueryFlattener.snakeCase).joined(separator: "_")
        return ParamDoc(jsPath: path, urlName: url ? name : nil, example: example, detail: String(localized: detail, bundle: .ui))
    }

    private static func base(_ path: String, _ url: String, _ example: String, _ detail: String.LocalizationValue) -> ParamDoc {
        ParamDoc(jsPath: path, urlName: url, example: example, detail: String(localized: detail, bundle: .ui))
    }

    /// Calculada a cada uso: os títulos seguem o idioma do app, que muda sem reabrir.
    public static var sections: [ParamSection] { [
        ParamSection(title: "Tela e mesa", symbol: "display.2", group: nil, params: [
            base("screen.id", "deskweb_screen", "37D8832A-…", "UUID estável do monitor"),
            base("screen.name", "deskweb_screen_name", "DELL P2419H", "Nome do monitor"),
            base("screen.index", "deskweb_screen_index", "2", "Ordem da tela (1 = principal)"),
            base("space.index", "deskweb_space", "3", "Mesa do Mission Control (ausente em app de tela cheia)"),
            base("space.id", "deskweb_space_id", "42", "Id interno da mesa"),
            base("space.count", "deskweb_space_count", "6", "Total de mesas desta tela"),
            ParamDoc(jsPath: "interactive", urlName: nil, example: "false", detail: String(localized: "Modo interação ligado", bundle: .ui)),
        ]),
        ParamSection(title: "Página padrão", symbol: "clock", group: nil, params: [
            base("settings.opacity", "deskweb_opacity", "0.85", "Opacidade da janela (0.2 a 1)"),
            base("settings.widgetOpacity", "deskweb_widget_opacity", "0.8", "Opacidade só dos widgets (0.2 a 1)"),
            base("settings.clock", "deskweb_clock", "1", "Relógio ligado (1) ou não (0)"),
            base("settings.seconds", "deskweb_seconds", "0", "Mostrar segundos"),
            base("settings.date", "deskweb_date", "1", "Mostrar data"),
            base("settings.context", "deskweb_context", "1", "Relógio clássico: mostrar tela e mesa"),
            base("settings.template", "deskweb_template", "sky", "Template da página padrão: sky (Céu ao vivo), classic ou panel (Painel do Mac)"),
            base("settings.city", "deskweb_city", "São Paulo", "Céu: nome da cidade"),
            base("settings.latitude", "deskweb_lat", "-23.5505", "Céu: latitude"),
            base("settings.longitude", "deskweb_lon", "-46.6333", "Céu: longitude"),
            base("settings.info", "deskweb_info", "1", "Céu: faixa de informações (nascer, pôr, lua)"),
            base("settings.infoBottom", "deskweb_info_bottom", "90", "Céu: distância da faixa até a borda inferior (pt)"),
            base("settings.skyContext", "deskweb_sky_context", "0", "Céu: mostrar tela e mesa"),
            base("settings.skyClock", "deskweb_sky_clock", "1", "Céu: hora no alto (1 ou 0)"),
            base("settings.skyDate", "deskweb_sky_date", "1", "Céu: data no alto (1 ou 0)"),
            base("settings.skyPlace", "deskweb_sky_place", "1", "Céu: cidade no alto (1 ou 0)"),
            base("settings.landscape", "deskweb_landscape", "mountains", "Céu: paisagem (mountains, hills, dunes, sea, city, forest, lake, field, station)"),
            base("settings.sunPath", "deskweb_sun_path", "1", "Céu: pontilhado do caminho do sol (1 ou 0)"),
            base("settings.weather", "deskweb_weather", "0", "Céu: clima ao vivo ligado (1 ou 0)"),
            base("settings.weatherEffects", "deskweb_weather_effects", "1", "Céu: chuva, nuvens e neve na cena (1 ou 0)"),
            base("settings.weatherInfo", "deskweb_weather_info", "1", "Céu: item Tempo na faixa de informações (1 ou 0)"),
            base("settings.panelGroups", "deskweb_panel_groups", "cpu,memory,network", "Painel: cartões exibidos (grupos do Monitoramento)"),
            base("settings.panelLayout", "deskweb_panel_layout", "grid", "Painel: disposição (grid ou column)"),
            base("settings.panelClock", "deskweb_panel_clock", "1", "Painel: relógio e data (1 ou 0)"),
            base("settings.panelCharts", "deskweb_panel_charts", "1", "Painel: gráficos do último minuto (1 ou 0)"),
            base("settings.panelAlerts", "deskweb_panel_alerts", "1", "Painel: alertas (1 ou 0)"),
        ]),
        ParamSection(title: "Idioma e formatos", symbol: "globe", group: nil, params: [
            base("format.locale", "deskweb_locale", "pt-BR", "Idioma e região para formatar datas e números (Intl)"),
            base("format.language", "deskweb_lang", "pt", "Idioma dos textos: pt, en ou es"),
            base("format.hourCycle", "deskweb_hour", "h23 · 24", "Relógio de 24 h (h23, na URL 24) ou 12 h (h12, na URL 12)"),
            base("format.temperatureUnit", "deskweb_temp", "celsius · c", "Temperatura: celsius ou fahrenheit (na URL c ou f)"),
            ParamDoc(jsPath: "format.windUnit", urlName: nil, example: "kmh", detail: String(localized: "Vento: kmh ou mph (acompanha a temperatura)", bundle: .ui)),
            base("format.dateStyle", "deskweb_date_style", "auto", "Estilo da data: auto, short, medium, long ou iso"),
            base("format.firstWeekday", "deskweb_week_start", "1", "Primeiro dia da semana (1 = domingo, 2 = segunda)"),
        ]),
        ParamSection(title: "CPU", symbol: MetricGroup.cpu.symbol, group: .cpu, params: [
            p("system.cpu.usage", "23.5", "Uso total (%)"),
            p("system.cpu.user", "15.2", "Uso por apps (%)"),
            p("system.cpu.system", "8.3", "Uso pelo sistema (%)"),
            p("system.cpu.cores", "40,12,…", "Uso por núcleo (%), na ordem do macOS"),
            p("system.cpu.load", "2.1,1.8,1.6", "Carga média de 1, 5 e 15 minutos"),
            p("system.cpu.count", "12", "Núcleos"),
            p("system.cpu.performanceCores", "6", "Núcleos de desempenho"),
            p("system.cpu.efficiencyCores", "6", "Núcleos de eficiência"),
            p("system.cpu.thermal", "nominal", "Estado térmico: nominal, fair, serious, critical"),
        ]),
        ParamSection(title: "Memória", symbol: MetricGroup.memory.symbol, group: .memory, params: [
            p("system.memory.total", "17179869184", "Total (bytes)"),
            p("system.memory.used", "11811160064", "Usada: apps + fixa + comprimida (bytes)"),
            p("system.memory.app", "7516192768", "Memória de apps (bytes)"),
            p("system.memory.wired", "2147483648", "Memória fixa do sistema (bytes)"),
            p("system.memory.compressed", "2147483648", "Comprimida (bytes)"),
            p("system.memory.free", "536870912", "Livre (bytes)"),
            p("system.memory.pressure", "normal", "Pressão: normal, warning, critical"),
            p("system.memory.swapTotal", "2147483648", "Swap total (bytes)"),
            p("system.memory.swapUsed", "1073741824", "Swap usado (bytes)"),
        ]),
        ParamSection(title: "Rede", symbol: MetricGroup.network.symbol, group: .network, params: [
            p("system.network.online", "1", "Conectado à internet"),
            p("system.network.type", "wifi", "Conexão: wifi, ethernet, cellular, other, none"),
            p("system.network.expensive", "0", "Rede de dados limitados (ex.: celular roteado)"),
            p("system.network.constrained", "0", "Modo de dados baixos"),
            p("system.network.vpn", "0", "VPN ativa (detectada pelas interfaces)"),
            p("system.network.localIP", "192.168.0.10", "IP local (IPv4)"),
            p("system.network.download", "1250000", "Download (bytes/s)"),
            p("system.network.upload", "84000", "Upload (bytes/s)"),
            p("system.network.totalDownload", "9876543210", "Recebido desde o boot (bytes)"),
            p("system.network.totalUpload", "123456789", "Enviado desde o boot (bytes)"),
            p("system.network.wifi.rssi", "-52", "Sinal do Wi-Fi (dBm; mais perto de 0 é melhor)"),
            p("system.network.wifi.noise", "-92", "Ruído do Wi-Fi (dBm)"),
            p("system.network.wifi.txRate", "866", "Velocidade do link Wi-Fi (Mbps)"),
        ]),
        ParamSection(title: "Disco", symbol: MetricGroup.disk.symbol, group: .disk, params: [
            p("system.disk.total", "994662584320", "Volume de inicialização: total (bytes)"),
            p("system.disk.free", "412316860416", "Volume de inicialização: livre (bytes)"),
            p("system.disk.used", "582345723904", "Volume de inicialização: usado (bytes)"),
            p("system.disk.read", "5242880", "Leitura (bytes/s)"),
            p("system.disk.write", "1048576", "Escrita (bytes/s)"),
            p("system.disk.volumes", "[{ name, path, total, free }]", "Volumes locais montados", url: false),
        ]),
        ParamSection(title: "Energia", symbol: MetricGroup.power.symbol, group: .power, params: [
            p("system.power.hasBattery", "1", "Tem bateria"),
            p("system.power.percent", "76", "Carga (%)"),
            p("system.power.charging", "0", "Carregando"),
            p("system.power.pluggedIn", "1", "Na tomada"),
            p("system.power.timeRemaining", "214", "Minutos até esvaziar (ou até carregar)"),
            p("system.power.lowPowerMode", "0", "Modo de Pouca Energia"),
        ]),
        ParamSection(title: "GPU", symbol: MetricGroup.gpu.symbol, group: .gpu, params: [
            p("system.gpu.usage", "18", "Uso da GPU (%)"),
        ]),
        ParamSection(title: "Sistema", symbol: MetricGroup.system.symbol, group: .system, params: [
            p("system.system.hostname", "MacBook Pro", "Nome do Mac"),
            p("system.system.osVersion", "26.7.3", "Versão do macOS"),
            p("system.system.model", "Mac15,7", "Identificador do modelo"),
            p("system.system.chip", "Apple M3 Pro", "Chip"),
            p("system.system.uptime", "86400", "Tempo ligado (segundos)"),
            p("system.system.bootTime", "2026-12-09T21:00:00Z", "Hora do boot (ISO 8601)"),
            p("system.system.appearance", "dark", "Aparência: dark ou light"),
        ]),
        ParamSection(title: "Uso", symbol: MetricGroup.activity.symbol, group: .activity, params: [
            p("system.activity.frontApp", "Visual Studio Code", "App em primeiro plano"),
            p("system.activity.frontAppId", "com.microsoft.VSCode", "Identificador do app em primeiro plano"),
            p("system.activity.idle", "42", "Segundos sem teclado e mouse"),
            p("system.activity.volume", "60", "Volume da saída de som (0–100)"),
            p("system.activity.muted", "0", "Som mudo"),
        ]),
        ParamSection(title: "Docker", symbol: MetricGroup.docker.symbol, group: .docker, params: [
            p("system.docker.available", "1", "Docker respondeu (0 com o Docker parado ou não instalado)"),
            p("system.docker.version", "29.1.3", "Versão do Docker Engine"),
            p("system.docker.engine", "Docker Desktop", "Onde o Engine roda (Docker Desktop, OrbStack, Colima…)"),
            p("system.docker.total", "23", "Containers (todos)"),
            p("system.docker.running", "15", "Containers rodando"),
            p("system.docker.paused", "0", "Containers pausados"),
            p("system.docker.stopped", "8", "Containers parados"),
            p("system.docker.unhealthy", "1", "Containers com healthcheck falhando"),
            p("system.docker.images", "60", "Imagens"),
            p("system.docker.volumes", "18", "Volumes (vem com a leitura de espaço, a cada 5 min)"),
            p("system.docker.cpus", "10", "Núcleos da VM do Docker"),
            p("system.docker.memoryTotal", "8319438848", "Memória da VM do Docker (bytes)"),
            p("system.docker.cpu", "37.5", "CPU somada dos containers rodando (%; 100 = um núcleo, como no docker stats)"),
            p("system.docker.memory", "1073741824", "Memória somada dos containers rodando (bytes)"),
            p("system.docker.storage.images", "41321012083", "Espaço das imagens (bytes)"),
            p("system.docker.storage.containers", "32145408", "Espaço da camada gravável dos containers (bytes)"),
            p("system.docker.storage.volumes", "3964749800", "Espaço dos volumes (bytes)"),
            p("system.docker.storage.buildCache", "22341235029", "Espaço do cache de build (bytes)"),
            p("system.docker.storage.total", "67659142320", "Espaço total do Docker (bytes)"),
            p("system.docker.storage.reclaimable", "48303702886", "Espaço que dá para liberar com prune (bytes)"),
            p("system.docker.containers",
              "[{ id, name, image, state, status, health, project, created, ports, cpu, memory, memoryLimit, networkRx, networkTx, blockRead, blockWrite, pids }]",
              "Containers, rodando primeiro. Uso (cpu, memory…) só nos que estão rodando", url: false),
        ]),
    ] }
}
