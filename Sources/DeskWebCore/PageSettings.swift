import Foundation

/// Template da página padrão (usada pelas telas sem URL própria).
public enum PageTemplate: String, Codable, CaseIterable, Identifiable {
    /// Paisagem com o céu do lugar e da hora: sol, lua e fase, nascer e pôr.
    case sky
    /// Relógio, data, tela e mesa (a página padrão original).
    case classic
    /// Cartões com CPU, memória, rede etc. do Monitoramento.
    case panel

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sky: return String(localized: "Céu ao vivo", bundle: .ui)
        case .classic: return String(localized: "Relógio clássico", bundle: .ui)
        case .panel: return String(localized: "Painel do Mac", bundle: .ui)
        }
    }

    public var summary: String {
        switch self {
        case .sky: return String(localized: "Sol, lua e céu do lugar e da hora", bundle: .ui)
        case .classic: return String(localized: "Relógio, data, tela e mesa", bundle: .ui)
        case .panel: return String(localized: "CPU, memória, rede e mais", bundle: .ui)
        }
    }
}

/// Paisagem do rodapé do Céu ao vivo. Os nomes são os mesmos do `?landscape=` da página.
public enum SkyLandscape: String, Codable, CaseIterable, Identifiable {
    case mountains, hills, dunes, sea, city, forest, lake, field, station

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mountains: return String(localized: "Montanhas", bundle: .ui)
        case .hills: return String(localized: "Colinas", bundle: .ui)
        case .dunes: return String(localized: "Dunas", bundle: .ui)
        case .sea: return String(localized: "Mar", bundle: .ui)
        case .city: return String(localized: "Cidade", bundle: .ui)
        case .forest: return String(localized: "Floresta", bundle: .ui)
        case .lake: return String(localized: "Lago", bundle: .ui)
        case .field: return String(localized: "Campo", bundle: .ui)
        case .station: return String(localized: "Estação", bundle: .ui)
        }
    }

    /// O que a paisagem tem de diferente, para a dica nos Ajustes.
    public var summary: String {
        switch self {
        case .mountains: return String(localized: "Picos com neve no inverno, névoa ao amanhecer, águia e cabana.", bundle: .ui)
        case .hills: return String(localized: "Moinho, pássaros ao entardecer e ovelhas.", bundle: .ui)
        case .dunes: return String(localized: "Caravana, areia soprada e céu mais estrelado.", bundle: .ui)
        case .sea: return String(localized: "Ondas, farol, barco, baleia e o reflexo do sol e da lua.", bundle: .ui)
        case .city: return String(localized: "Janelas que seguem a CPU, faróis, aviões e fogos no Réveillon.", bundle: .ui)
        case .forest: return String(localized: "Pinheiros, neblina de manhã, coruja à noite e folhas no outono.", bundle: .ui)
        case .lake: return String(localized: "Montanhas refletidas, patos, peixes e ondinhas no modo interação.", bundle: .ui)
        case .field: return String(localized: "Capim ao vento, flores da estação, borboletas e vagalumes.", bundle: .ui)
        case .station: return String(localized: "Trem-bala, metrô na estação central, trem de carga e passagem de nível.", bundle: .ui)
        }
    }
}

/// Disposição dos cartões do Painel do Mac.
public enum PanelLayout: String, Codable, CaseIterable, Identifiable {
    /// Grade no centro da tela.
    case grid
    /// Coluna estreita à direita, deixando o resto da mesa livre.
    case column

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .grid: return String(localized: "Grade", bundle: .ui)
        case .column: return String(localized: "Coluna à direita", bundle: .ui)
        }
    }
}

/// Ajustes de exibição, passados à página do mesmo jeito que a tela e a mesa:
/// query `deskweb_*` no carregamento e `window.deskweb.settings` ao vivo.
public struct PageSettings: Codable, Equatable {
    public static let minOpacity = 0.2
    /// Distância da faixa de informações do Céu até a borda inferior, em pontos.
    public static let infoBottomRange = 24...240

    /// Opacidade da janela (0.2 a 1). Abaixo de 1, o papel de parede do macOS aparece por trás.
    public var opacity: Double {
        didSet { opacity = Self.clamp(opacity) }
    }
    /// Opacidade só da camada de widgets da página padrão (0.2 a 1), por cima da opacidade da janela.
    public var widgetOpacity: Double {
        didSet { widgetOpacity = Self.clamp(widgetOpacity) }
    }

    // Relógio clássico
    public var clock: Bool
    public var seconds: Bool
    public var date: Bool
    public var context: Bool

    // Template e Céu ao vivo
    public var template: PageTemplate
    public var city: String
    public var latitude: Double {
        didSet { latitude = Self.clamp(latitude, to: -90...90) }
    }
    public var longitude: Double {
        didSet { longitude = Self.clamp(longitude, to: -180...180) }
    }
    /// Faixa inferior com nascer e pôr do sol, lua e nota.
    public var info: Bool
    public var infoBottom: Int {
        didSet { infoBottom = Self.clamp(infoBottom) }
    }
    /// Etiqueta "Tela 1 · Mesa 2 de 3" no Céu.
    public var skyContext: Bool
    /// Hora, data e cidade no alto do Céu (cada uma pode ser desligada).
    public var skyClock: Bool
    public var skyDate: Bool
    public var skyPlace: Bool
    public var landscape: SkyLandscape
    /// Pontilhado do caminho do sol e da lua no céu.
    public var sunPath: Bool
    /// Clima ao vivo (Open-Meteo, buscado pelo app). Desligado por padrão: liga manda a coordenada para a API.
    public var weather: Bool
    /// Chuva, nuvens, neve etc. na cena. Desligado, o clima só aparece na faixa de informações.
    public var weatherEffects: Bool
    /// Item "Tempo" (temperatura e condição) na faixa de informações.
    public var weatherInfo: Bool

    // Painel do Mac
    /// Cartões exibidos, sempre na ordem de `MetricGroup.allCases`.
    public var panelGroups: [MetricGroup] {
        didSet { panelGroups = Self.ordered(panelGroups) }
    }
    public var panelLayout: PanelLayout
    public var panelClock: Bool
    /// Gráfico do último minuto nos cartões.
    public var panelCharts: Bool
    /// Destaca o cartão quando algo passa do limite (CPU alta, memória sob pressão, bateria fraca).
    public var panelAlerts: Bool

    /// Idioma, data, hora e temperatura (valem para o app todo).
    public var formats: FormatSettings
    /// Ajustes › Energia (valem para o app todo).
    public var energy: EnergySettings
    /// Ajustes › Tela de bloqueio (foto do papel de parede no macOS).
    public var lockScreen: LockScreenSettings
    /// Papel de parede da Galeria selecionado (ex.: "ceu-estacao", "relogio-classico", "painel-mac").
    public var wallpaperId: String?
    /// Valores salvos para as opções declaradas pelo papel de parede ativo.
    public var wallpaperOptions: [String: WallpaperOptionValue]?

    public static let defaultPanelGroups: [MetricGroup] = [.cpu, .memory, .network, .disk, .power, .system]

    public init(opacity: Double = 1, widgetOpacity: Double = 1, clock: Bool = true, seconds: Bool = false, date: Bool = true, context: Bool = true,
                template: PageTemplate = .sky, city: String = "São Paulo",
                latitude: Double = -23.5505, longitude: Double = -46.6333,
                info: Bool = true, infoBottom: Int = 90, skyContext: Bool = false,
                landscape: SkyLandscape = .mountains, sunPath: Bool = true,
                weather: Bool = false, weatherEffects: Bool = true, weatherInfo: Bool = true,
                panelGroups: [MetricGroup] = PageSettings.defaultPanelGroups, panelLayout: PanelLayout = .grid,
                panelClock: Bool = true, panelCharts: Bool = true, panelAlerts: Bool = true,
                skyClock: Bool = true, skyDate: Bool = true, skyPlace: Bool = true,
                formats: FormatSettings = FormatSettings(), energy: EnergySettings = EnergySettings(),
                lockScreen: LockScreenSettings = LockScreenSettings(),
                wallpaperId: String? = nil, wallpaperOptions: [String: WallpaperOptionValue]? = nil) {
        self.opacity = Self.clamp(opacity)
        self.widgetOpacity = Self.clamp(widgetOpacity)
        self.clock = clock
        self.seconds = seconds
        self.date = date
        self.context = context
        self.template = template
        self.city = city
        self.latitude = Self.clamp(latitude, to: -90...90)
        self.longitude = Self.clamp(longitude, to: -180...180)
        self.info = info
        self.infoBottom = Self.clamp(infoBottom)
        self.skyContext = skyContext
        self.landscape = landscape
        self.sunPath = sunPath
        self.weather = weather
        self.weatherEffects = weatherEffects
        self.weatherInfo = weatherInfo
        self.panelGroups = Self.ordered(panelGroups)
        self.panelLayout = panelLayout
        self.panelClock = panelClock
        self.panelCharts = panelCharts
        self.panelAlerts = panelAlerts
        self.skyClock = skyClock
        self.skyDate = skyDate
        self.skyPlace = skyPlace
        self.formats = formats
        self.energy = energy
        self.lockScreen = lockScreen
        self.wallpaperId = wallpaperId
        self.wallpaperOptions = wallpaperOptions
    }

    /// Chaves ausentes (versões antigas) ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = PageSettings()
        let templateName = try c.decodeIfPresent(String.self, forKey: .template)
        let landscapeName = try c.decodeIfPresent(String.self, forKey: .landscape)
        let groupNames = try c.decodeIfPresent([String].self, forKey: .panelGroups)
        let layoutName = try c.decodeIfPresent(String.self, forKey: .panelLayout)
        self.init(
            opacity: try c.decodeIfPresent(Double.self, forKey: .opacity) ?? base.opacity,
            widgetOpacity: try c.decodeIfPresent(Double.self, forKey: .widgetOpacity) ?? base.widgetOpacity,
            clock: try c.decodeIfPresent(Bool.self, forKey: .clock) ?? base.clock,
            seconds: try c.decodeIfPresent(Bool.self, forKey: .seconds) ?? base.seconds,
            date: try c.decodeIfPresent(Bool.self, forKey: .date) ?? base.date,
            context: try c.decodeIfPresent(Bool.self, forKey: .context) ?? base.context,
            template: templateName.flatMap(PageTemplate.init(rawValue:)) ?? base.template,
            city: try c.decodeIfPresent(String.self, forKey: .city) ?? base.city,
            latitude: try c.decodeIfPresent(Double.self, forKey: .latitude) ?? base.latitude,
            longitude: try c.decodeIfPresent(Double.self, forKey: .longitude) ?? base.longitude,
            info: try c.decodeIfPresent(Bool.self, forKey: .info) ?? base.info,
            infoBottom: try c.decodeIfPresent(Int.self, forKey: .infoBottom) ?? base.infoBottom,
            skyContext: try c.decodeIfPresent(Bool.self, forKey: .skyContext) ?? base.skyContext,
            landscape: landscapeName.flatMap(SkyLandscape.init(rawValue:)) ?? base.landscape,
            sunPath: try c.decodeIfPresent(Bool.self, forKey: .sunPath) ?? base.sunPath,
            weather: try c.decodeIfPresent(Bool.self, forKey: .weather) ?? base.weather,
            weatherEffects: try c.decodeIfPresent(Bool.self, forKey: .weatherEffects) ?? base.weatherEffects,
            weatherInfo: try c.decodeIfPresent(Bool.self, forKey: .weatherInfo) ?? base.weatherInfo,
            panelGroups: groupNames.map { $0.compactMap(MetricGroup.init(rawValue:)) } ?? base.panelGroups,
            panelLayout: layoutName.flatMap(PanelLayout.init(rawValue:)) ?? base.panelLayout,
            panelClock: try c.decodeIfPresent(Bool.self, forKey: .panelClock) ?? base.panelClock,
            panelCharts: try c.decodeIfPresent(Bool.self, forKey: .panelCharts) ?? base.panelCharts,
            panelAlerts: try c.decodeIfPresent(Bool.self, forKey: .panelAlerts) ?? base.panelAlerts,
            skyClock: try c.decodeIfPresent(Bool.self, forKey: .skyClock) ?? base.skyClock,
            skyDate: try c.decodeIfPresent(Bool.self, forKey: .skyDate) ?? base.skyDate,
            skyPlace: try c.decodeIfPresent(Bool.self, forKey: .skyPlace) ?? base.skyPlace,
            formats: (try? c.decodeIfPresent(FormatSettings.self, forKey: .formats)) ?? base.formats,
            energy: (try? c.decodeIfPresent(EnergySettings.self, forKey: .energy)) ?? base.energy,
            lockScreen: (try? c.decodeIfPresent(LockScreenSettings.self, forKey: .lockScreen)) ?? base.lockScreen,
            wallpaperId: try? c.decodeIfPresent(String.self, forKey: .wallpaperId),
            wallpaperOptions: try? c.decodeIfPresent([String: WallpaperOptionValue].self, forKey: .wallpaperOptions)
        )
    }

    public var queryItems: [URLQueryItem] {
        let posix = Locale(identifier: "en_US_POSIX")
        let flag = { (value: Bool) in value ? "1" : "0" }
        return [
            URLQueryItem(name: "deskweb_opacity", value: String(format: "%.2f", locale: posix, opacity)),
            URLQueryItem(name: "deskweb_widget_opacity", value: String(format: "%.2f", locale: posix, widgetOpacity)),
            URLQueryItem(name: "deskweb_clock", value: flag(clock)),
            URLQueryItem(name: "deskweb_seconds", value: flag(seconds)),
            URLQueryItem(name: "deskweb_date", value: flag(date)),
            URLQueryItem(name: "deskweb_context", value: flag(context)),
            URLQueryItem(name: "deskweb_template", value: template.rawValue),
            URLQueryItem(name: "deskweb_city", value: city),
            URLQueryItem(name: "deskweb_lat", value: String(format: "%.4f", locale: posix, latitude)),
            URLQueryItem(name: "deskweb_lon", value: String(format: "%.4f", locale: posix, longitude)),
            URLQueryItem(name: "deskweb_info", value: flag(info)),
            URLQueryItem(name: "deskweb_info_bottom", value: String(infoBottom)),
            URLQueryItem(name: "deskweb_sky_context", value: flag(skyContext)),
            URLQueryItem(name: "deskweb_sky_clock", value: flag(skyClock)),
            URLQueryItem(name: "deskweb_sky_date", value: flag(skyDate)),
            URLQueryItem(name: "deskweb_sky_place", value: flag(skyPlace)),
            URLQueryItem(name: "deskweb_landscape", value: landscape.rawValue),
            URLQueryItem(name: "deskweb_sun_path", value: flag(sunPath)),
            URLQueryItem(name: "deskweb_weather", value: flag(weather)),
            URLQueryItem(name: "deskweb_weather_effects", value: flag(weatherEffects)),
            URLQueryItem(name: "deskweb_weather_info", value: flag(weatherInfo)),
            URLQueryItem(name: "deskweb_panel_groups", value: panelGroups.map(\.rawValue).joined(separator: ",")),
            URLQueryItem(name: "deskweb_panel_layout", value: panelLayout.rawValue),
            URLQueryItem(name: "deskweb_panel_clock", value: flag(panelClock)),
            URLQueryItem(name: "deskweb_panel_charts", value: flag(panelCharts)),
            URLQueryItem(name: "deskweb_panel_alerts", value: flag(panelAlerts)),
        ]
    }

    /// Liga ou desliga um cartão do painel.
    public mutating func setPanel(_ group: MetricGroup, _ on: Bool) {
        panelGroups = on ? panelGroups + [group] : panelGroups.filter { $0 != group }
    }

    /// Sem repetidos, na ordem de `MetricGroup.allCases`.
    private static func ordered(_ groups: [MetricGroup]) -> [MetricGroup] {
        MetricGroup.allCases.filter(groups.contains)
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(1, max(minOpacity, value))
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return 0 }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private static func clamp(_ value: Int) -> Int {
        min(infoBottomRange.upperBound, max(infoBottomRange.lowerBound, value))
    }
}
