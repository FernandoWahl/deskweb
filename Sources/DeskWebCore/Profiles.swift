import Foundation

/// Símbolo do perfil (um conjunto fixo, desenhado com SF Symbols no app).
public enum ProfileSymbol: String, Codable, CaseIterable, Identifiable {
    case star, briefcase, house, moon, book, gamecontroller, airplane, heart

    public var id: String { rawValue }

    /// Nome do SF Symbol.
    public var systemName: String {
        switch self {
        case .star: return "star.fill"
        case .briefcase: return "briefcase.fill"
        case .house: return "house.fill"
        case .moon: return "moon.fill"
        case .book: return "book.fill"
        case .gamecontroller: return "gamecontroller.fill"
        case .airplane: return "airplane"
        case .heart: return "heart.fill"
        }
    }
}

public enum ProfileColor: String, Codable, CaseIterable, Identifiable {
    case blue, green, orange, red, purple, pink, teal, gray

    public var id: String { rawValue }
}

/// O que uma tela mostra num perfil, quando a pessoa escolheu.
public struct ScreenContent: Codable, Equatable {
    public enum Kind: String, Codable, CaseIterable, Identifiable {
        /// O papel de parede do perfil.
        case wallpaper
        /// Fotos e vídeos só desta tela.
        case media
        case site
        /// O DeskWeb não aparece: fica o papel de parede do sistema.
        case nothing = "none"

        public var id: String { rawValue }
    }

    public var kind: Kind
    /// Arquivos e pastas; ficam guardados ao trocar de tipo.
    public var media: [String]

    public init(kind: Kind, media: [String] = []) {
        self.kind = kind
        self.media = media
    }

    /// Um tipo que esta versão não conhece mostra o papel de parede, sem levar as outras telas.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .wallpaper
        media = (try? c.decode([String].self, forKey: .media)) ?? []
    }
}

/// Um perfil: página padrão (e os ajustes dela), widgets por tela e URLs por tela.
/// Idioma, Energia e Monitoramento ficam fora: valem para todos os perfis.
public struct Profile: Codable, Equatable, Identifiable {
    /// O perfil criado na migração, com a configuração de antes. Não pode ser apagado.
    public static let defaultID = "default"

    public var id: String
    public var name: String
    public var symbol: ProfileSymbol
    public var color: ProfileColor
    public var defaultURL: String?
    /// URL própria de cada tela (pela chave da tela).
    public var urls: [String: String]
    /// O que cada tela mostra. Sem escolha: a URL dela, senão a padrão, senão o papel de parede.
    public var contents: [String: ScreenContent]
    /// Ajustes da página padrão. `formats` e `energy` daqui são ignorados (os globais valem).
    public var page: PageSettings
    public var widgets: [String: ScreenWidgets]
    /// Ajustes › Perfis › Durante reuniões.
    public var meeting: MeetingSettings

    public init(id: String = UUID().uuidString, name: String, symbol: ProfileSymbol = .star, color: ProfileColor = .blue,
                defaultURL: String? = nil, urls: [String: String] = [:], page: PageSettings = PageSettings(),
                widgets: [String: ScreenWidgets] = [:], meeting: MeetingSettings = MeetingSettings(),
                contents: [String: ScreenContent] = [:]) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.defaultURL = defaultURL
        self.urls = urls
        self.page = page
        self.widgets = widgets
        self.meeting = meeting
        self.contents = contents
    }

    public var isDefault: Bool { id == Self.defaultID }

    /// URL que a tela mostra; nil com papel de parede, fotos ou nada.
    public func url(on screen: String) -> String? {
        let kind = contents[screen]?.kind ?? .site
        return kind == .site ? urls[screen] ?? defaultURL : nil
    }

    public func kind(on screen: String) -> ScreenContent.Kind {
        contents[screen]?.kind ?? (url(on: screen) == nil ? .wallpaper : .site)
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "",
            symbol: (try? c.decodeIfPresent(String.self, forKey: .symbol)).flatMap { $0.flatMap(ProfileSymbol.init(rawValue:)) } ?? .star,
            color: (try? c.decodeIfPresent(String.self, forKey: .color)).flatMap { $0.flatMap(ProfileColor.init(rawValue:)) } ?? .blue,
            defaultURL: try? c.decodeIfPresent(String.self, forKey: .defaultURL),
            urls: (try? c.decodeIfPresent([String: String].self, forKey: .urls)) ?? [:],
            page: (try? c.decodeIfPresent(PageSettings.self, forKey: .page)) ?? PageSettings(),
            widgets: (try? c.decodeIfPresent([String: ScreenWidgets].self, forKey: .widgets)) ?? [:],
            meeting: (try? c.decodeIfPresent(MeetingSettings.self, forKey: .meeting)) ?? MeetingSettings(),
            contents: (try? c.decodeIfPresent([String: ScreenContent].self, forKey: .contents)) ?? [:]
        )
    }

    /// Cópia com outro id e nome (para Duplicar e "Começar de uma cópia").
    public func copy(name: String, symbol: ProfileSymbol, color: ProfileColor) -> Profile {
        var copy = self
        copy.id = UUID().uuidString
        copy.name = name
        copy.symbol = symbol
        copy.color = color
        return copy
    }

    /// Resumo para listas: "Céu ao vivo · 3 widgets · 1 URL".
    public var widgetCount: Int { widgets.values.reduce(0) { $0 + $1.widgets.count } }
    public var urlCount: Int { urls.count + (defaultURL == nil ? 0 : 1) }
}
