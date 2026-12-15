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
    /// Ajustes da página padrão. `formats` e `energy` daqui são ignorados (os globais valem).
    public var page: PageSettings
    public var widgets: [String: ScreenWidgets]
    /// Ajustes › Perfis › Durante reuniões.
    public var meeting: MeetingSettings

    public init(id: String = UUID().uuidString, name: String, symbol: ProfileSymbol = .star, color: ProfileColor = .blue,
                defaultURL: String? = nil, urls: [String: String] = [:], page: PageSettings = PageSettings(),
                widgets: [String: ScreenWidgets] = [:], meeting: MeetingSettings = MeetingSettings()) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.defaultURL = defaultURL
        self.urls = urls
        self.page = page
        self.widgets = widgets
        self.meeting = meeting
    }

    public var isDefault: Bool { id == Self.defaultID }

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
            meeting: (try? c.decodeIfPresent(MeetingSettings.self, forKey: .meeting)) ?? MeetingSettings()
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
