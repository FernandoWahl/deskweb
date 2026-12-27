import Foundation

/// Papel de parede da Galeria (*.wallpaper.vue) compilado e pronto para o host web montar.
public struct WallpaperPageDefinition: Codable, Equatable {
    public var id: String
    public var name: String
    public var code: String?
    public var css: String?
    public var options: [String: WallpaperOptionValue]
    public var error: String?

    public init(id: String, name: String, code: String? = nil, css: String? = nil,
                options: [String: WallpaperOptionValue] = [:], error: String? = nil) {
        self.id = id
        self.name = name
        self.code = code
        self.css = css
        self.options = options
        self.error = error
    }

    public init(_ wallpaper: LibraryWallpaper, chosen: [String: WallpaperOptionValue]? = nil) {
        self.id = wallpaper.id
        self.name = wallpaper.title
        self.code = wallpaper.compiled?.code
        self.css = wallpaper.compiled?.css
        self.options = wallpaper.compiled?.manifest.resolveForPage(chosen) ?? (chosen ?? [:])
        self.error = wallpaper.error?.localizedDescription
    }

    /// Versão para a foto da tela de bloqueio; nil quando o papel de parede não serve para ela.
    public static func lockScreen(_ wallpaper: LibraryWallpaper, chosen: [String: WallpaperOptionValue]? = nil) -> WallpaperPageDefinition? {
        guard let compiled = wallpaper.compiled, compiled.manifest.lockScreen != nil else { return nil }
        return WallpaperPageDefinition(id: wallpaper.id, name: wallpaper.title, code: compiled.code, css: compiled.css,
                                       options: compiled.manifest.resolveForLockScreen(chosen))
    }
}

/// O que a página recebe sobre onde está: tela, workspace (Space) e modo interação.
/// Vai como query string (`deskweb_*`) ao carregar e como `window.deskweb` no JavaScript.
public struct DeskContext: Codable, Equatable {
    public struct Screen: Codable, Equatable {
        public var id: String      // UUID estável do monitor
        public var name: String    // nome exibido pelo macOS
        public var index: Int      // 1 = tela principal; muda conforme a ordem das telas

        public init(id: String, name: String, index: Int) {
            self.id = id
            self.name = name
            self.index = index
        }
    }

    public struct Space: Codable, Equatable {
        public var index: Int?     // "Mesa N" do Mission Control; nil em app em tela cheia
        public var id: Int?        // id interno do macOS (estável enquanto o Space existir)
        public var count: Int?     // total de mesas desta tela (sem contar apps em tela cheia)
        public var fullscreen: Bool

        public init(index: Int?, id: Int?, count: Int? = nil, fullscreen: Bool) {
            self.index = index
            self.id = id
            self.count = count
            self.fullscreen = fullscreen
        }
    }

    public static let queryPrefix = "deskweb_"

    /// Sistema em que o app roda: `macos` ou `windows` (contract/README.md).
    public var platform: String
    public var screen: Screen
    public var space: Space?
    public var interactive: Bool
    public var settings: PageSettings
    /// Tempo atual (Open-Meteo), só com o clima ligado nos Ajustes e já buscado. Só no JavaScript.
    public var weather: WeatherSnapshot?
    /// Camada de widgets da tela. Só no JavaScript; nil fora da página padrão.
    public var widgets: WidgetLayer?
    /// Idioma e formatos já resolvidos (locale, hora 12/24, °C/°F...).
    public var format: ResolvedFormat
    /// Movimento reduzido pedido em Ajustes › Energia (sempre, ou só na bateria). As páginas padrão tiram
    /// chuva, estrelas piscando, ondas e bichos; páginas por URL podem seguir o mesmo valor.
    public var reducedMotion: Bool
    /// Em reunião, com o perfil pedindo "Menos movimento": os Céus tiram eventos raros e raios e acalmam o vento.
    public var calm: Bool
    /// Sessões dos agentes de IA (Ajustes › Agentes). Sempre um array no app novo; vazio com a conexão desligada.
    public var agents: [AgentSession]?
    /// Cards da caixa de entrada (webhook e MCP), mais recentes primeiro.
    public var inbox: [InboxCard]?
    /// Eventos dos calendários do Mac (Ajustes › Monitoramento). Só na página padrão, onde ficam os widgets:
    /// páginas por URL recebem `null`, porque podem ser sites de terceiros.
    public var calendar: CalendarFeed?
    /// Lembretes por fazer, com a mesma regra da agenda.
    public var reminders: RemindersFeed?
    /// Papel de parede da Galeria compilado para a página padrão; nil quando nenhum está ativo/instalado.
    public var wallpaper: WallpaperPageDefinition?
    /// Endereço de cada conta de Ajustes › Contas, por id, sem a chave: os widgets montam links com ele.
    /// Só na página padrão.
    public var accounts: [String: String]?
    /// Música ou vídeo tocando (Ajustes › Monitoramento › Tocando agora). Só na página padrão, com a regra da agenda.
    public var nowPlaying: NowPlaying?
    /// Perfis, por que o atual vale e as próximas trocas. Só na página padrão, com a regra da agenda.
    public var profiles: ProfileFeed?
    /// Órbita da ISS (Celestrak), para os Céus mostrarem as passagens. Só com um Céu ativo.
    public var iss: OrbitElements?

    public init(screen: Screen, space: Space?, interactive: Bool, settings: PageSettings = PageSettings(),
                weather: WeatherSnapshot? = nil, widgets: WidgetLayer? = nil, format: ResolvedFormat = .fallback,
                reducedMotion: Bool = false, calm: Bool = false, agents: [AgentSession]? = nil, inbox: [InboxCard]? = nil,
                calendar: CalendarFeed? = nil, reminders: RemindersFeed? = nil,
                wallpaper: WallpaperPageDefinition? = nil, accounts: [String: String]? = nil,
                nowPlaying: NowPlaying? = nil, profiles: ProfileFeed? = nil, iss: OrbitElements? = nil, platform: String = "macos") {
        self.platform = platform
        self.screen = screen
        self.space = space
        self.interactive = interactive
        self.settings = settings
        self.weather = weather
        self.widgets = widgets
        self.format = format
        self.reducedMotion = reducedMotion
        self.calm = calm
        self.agents = agents
        self.inbox = inbox
        self.calendar = calendar
        self.reminders = reminders
        self.wallpaper = wallpaper
        self.accounts = accounts
        self.nowPlaying = nowPlaying
        self.profiles = profiles
        self.iss = iss
    }

    public var queryItems: [URLQueryItem] {
        var items = [
            URLQueryItem(name: "deskweb_screen", value: screen.id),
            URLQueryItem(name: "deskweb_screen_name", value: screen.name),
            URLQueryItem(name: "deskweb_screen_index", value: String(screen.index)),
        ]
        if let index = space?.index { items.append(URLQueryItem(name: "deskweb_space", value: String(index))) }
        if let id = space?.id { items.append(URLQueryItem(name: "deskweb_space_id", value: String(id))) }
        if let count = space?.count { items.append(URLQueryItem(name: "deskweb_space_count", value: String(count))) }
        items.append(URLQueryItem(name: "deskweb_reduced_motion", value: reducedMotion ? "1" : "0"))
        return items + settings.queryItems + format.queryItems
    }

    /// Acrescenta os parâmetros à URL, preservando a query e o fragmento originais
    /// e substituindo `deskweb_*` que já existam.
    public func applying(to url: URL, extra: [URLQueryItem] = []) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let kept = (components.queryItems ?? []).filter { !$0.name.hasPrefix(Self.queryPrefix) }
        components.queryItems = kept + queryItems + extra
        return components.url ?? url
    }

    public func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self), var text = String(data: data, encoding: .utf8) else { return "{}" }
        // Sem clima, widgets, agenda ou papel de parede, manda `null` para a página apagar o anterior (o `assign` da ponte só sobrescreve chaves).
        let missing = [("weather", weather == nil), ("widgets", widgets == nil),
                       ("calendar", calendar == nil), ("reminders", reminders == nil),
                       ("wallpaper", wallpaper == nil), ("nowPlaying", nowPlaying == nil), ("profiles", profiles == nil),
                       ("iss", iss == nil)]
        for (key, missing) in missing where missing && text.hasSuffix("}") {
            text.removeLast()
            text += ",\"\(key)\":null}"
        }
        return text
    }
}
