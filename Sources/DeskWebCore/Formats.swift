import Foundation

/// Idioma do app (Ajustes, menu da barra, textos das páginas padrão): "system", "pt" (o português do código)
/// ou o código de um arquivo em `locales/` ("en", "es"...). Idioma novo não precisa mexer aqui.
public struct AppLanguage: RawRepresentable, Codable, Hashable, Identifiable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ code: String) { self.rawValue = code }

    public static let system = AppLanguage("system")
    public static let pt = AppLanguage(AppLocalization.sourceCode)

    public var id: String { rawValue }

    /// Igual ao sistema, português e os idiomas instalados, na ordem do menu.
    public static var choices: [AppLanguage] { [.system] + AppLocalization.codes.map { AppLanguage($0) } }

    /// Nome no próprio idioma (como os Ajustes do Sistema mostram).
    public var nativeName: String {
        if self == .system { return String(localized: "Igual ao sistema", bundle: .ui) }
        return AppLocalization.pack(rawValue)?.name ?? rawValue
    }

    /// Região padrão quando o usuário não escolhe uma.
    var defaultRegion: String { AppLocalization.pack(rawValue)?.region ?? "US" }

    /// Código para `AppleLanguages` (nil = seguir o sistema).
    public var appleLanguage: String? {
        self == .system ? nil : AppLocalization.pack(rawValue)?.folder ?? rawValue
    }

    /// Idioma do código (o "es" de "es-MX"), para montar o locale com a região.
    var baseLanguage: String { String(rawValue.split(separator: "-").first ?? Substring(rawValue)) }

    /// O idioma disponível mais próximo da lista de idiomas preferidos do sistema (inglês se nenhum).
    public static func supported(from preferred: [String], available: [String] = AppLocalization.codes) -> AppLanguage {
        let codes = available.map { $0.lowercased() }
        for code in preferred.map({ $0.lowercased() }) {
            if let exact = available.first(where: { code == $0.lowercased() || code.hasPrefix($0.lowercased() + "-") }) {
                return AppLanguage(exact)
            }
            let base = code.split(separator: "-").first.map(String.init) ?? code
            if let index = codes.firstIndex(where: { $0 == base || $0.hasPrefix(base + "-") }) { return AppLanguage(available[index]) }
        }
        return codes.contains("en") ? AppLanguage("en") : .pt
    }
}

public enum HourCycle: String, Codable, CaseIterable, Identifiable {
    case system, h24, h12
    public var id: String { rawValue }
}

public enum TemperatureUnit: String, Codable, CaseIterable, Identifiable {
    case celsius, fahrenheit
    public var id: String { rawValue }

    public func convert(celsius value: Double) -> Double {
        self == .fahrenheit ? value * 9 / 5 + 32 : value
    }
}

/// Estilo da data. `auto`: cada página usa o seu (o Céu por extenso, o Painel abreviado).
public enum DateStyle: String, Codable, CaseIterable, Identifiable {
    case auto, short, medium, long, iso
    public var id: String { rawValue }
}

/// Escolhas de idioma e formatos, gravadas com os ajustes da página.
public struct FormatSettings: Codable, Equatable {
    public static let regions = ["BR", "PT", "US", "GB", "CA", "AU", "IE", "ES", "MX", "AR", "DE", "FR", "IT"]

    public var language: AppLanguage
    /// Código ISO da região (BR, US...); nil = automático (a do sistema, ou a do idioma escolhido).
    public var region: String?
    public var date: DateStyle
    public var hour: HourCycle
    public var temperature: TemperatureUnit
    /// 1 = domingo, 2 = segunda; nil = o da região.
    public var firstWeekday: Int? {
        didSet { if let day = firstWeekday, !(1...7).contains(day) { firstWeekday = nil } }
    }

    public init(language: AppLanguage = .system, region: String? = nil, date: DateStyle = .auto,
                hour: HourCycle = .system, temperature: TemperatureUnit = .celsius, firstWeekday: Int? = nil) {
        self.language = language
        self.region = region
        self.date = date
        self.hour = hour
        self.temperature = temperature
        self.firstWeekday = firstWeekday.flatMap { (1...7).contains($0) ? $0 : nil }
    }

    /// Valores inválidos (versões futuras, edição manual) voltam ao padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let text = { (key: CodingKeys) in try? c.decodeIfPresent(String.self, forKey: key) }
        // Qualquer código com cara de idioma ("en", "pt-PT"): o arquivo pode chegar depois; resolved() cuida do resto.
        let language = text(.language).flatMap { $0.range(of: #"^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$"#, options: .regularExpression) != nil ? AppLanguage($0) : nil }
        self.init(language: language ?? .system,
                  region: text(.region).flatMap { $0.count == 2 ? $0.uppercased() : nil },
                  date: text(.date).flatMap(DateStyle.init(rawValue:)) ?? .auto,
                  hour: text(.hour).flatMap(HourCycle.init(rawValue:)) ?? .system,
                  temperature: text(.temperature).flatMap(TemperatureUnit.init(rawValue:)) ?? .celsius,
                  firstWeekday: try? c.decodeIfPresent(Int.self, forKey: .firstWeekday))
    }

    private enum CodingKeys: String, CodingKey { case language, region, date, hour, temperature, firstWeekday }

    /// O que vale de fato, com "igual ao sistema" já trocado pelos valores do Mac.
    public func resolved(system: SystemFormat) -> ResolvedFormat {
        // Um idioma que não está mais instalado (arquivo removido) volta a seguir o sistema.
        let chosen = self.language == .system || !AppLocalization.codes.contains(self.language.rawValue) ? AppLanguage.system : self.language
        let language = chosen == .system ? AppLanguage.supported(from: system.languages) : chosen
        let region = self.region ?? (chosen == .system ? (system.region ?? language.defaultRegion) : language.defaultRegion)
        let locale = "\(language.baseLanguage)-\(region)"
        let use24h: Bool
        switch hour {
        case .system: use24h = system.uses24Hour
        case .h24: use24h = true
        case .h12: use24h = false
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: locale)
        return ResolvedFormat(locale: locale, language: language.rawValue, hourCycle: use24h ? "h23" : "h12",
                              temperatureUnit: temperature.rawValue, windUnit: temperature == .fahrenheit ? "mph" : "kmh",
                              dateStyle: date.rawValue, firstWeekday: firstWeekday ?? calendar.firstWeekday)
    }
}

/// Preferências do Mac usadas quando a escolha é "igual ao sistema".
public struct SystemFormat: Equatable {
    public var languages: [String]
    public var region: String?
    public var uses24Hour: Bool

    public init(languages: [String], region: String?, uses24Hour: Bool) {
        self.languages = languages
        self.region = region
        self.uses24Hour = uses24Hour
    }

    /// As do Mac agora. A hora lê o formato do sistema ("j" vira "HH" ou "h a").
    public static var current: SystemFormat {
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: Locale.autoupdatingCurrent) ?? "HH"
        let region: String?
        if #available(macOS 13, *) { region = Locale.autoupdatingCurrent.region?.identifier } else { region = Locale.autoupdatingCurrent.regionCode }
        // A lista global: a do processo inclui o idioma escolhido só para o DeskWeb (AppleLanguages do app).
        let global = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                            kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        return SystemFormat(languages: global ?? Locale.preferredLanguages, region: region, uses24Hour: !pattern.contains("a"))
    }
}

/// O que as páginas e os widgets recebem em `format` (e na URL como `deskweb_locale` etc.).
public struct ResolvedFormat: Codable, Equatable {
    /// BCP 47, para `Intl` no JavaScript: "pt-BR", "en-US"...
    public var locale: String
    /// Código do idioma dos textos ("pt", "en", "es"... o nome do arquivo em `locales/`).
    public var language: String
    /// "h23" ou "h12"
    public var hourCycle: String
    /// "celsius" ou "fahrenheit"
    public var temperatureUnit: String
    /// "kmh" ou "mph" (acompanha a temperatura)
    public var windUnit: String
    /// auto, short, medium, long ou iso
    public var dateStyle: String
    /// 1 = domingo, 2 = segunda
    public var firstWeekday: Int

    public var queryItems: [URLQueryItem] {
        [
            URLQueryItem(name: "deskweb_locale", value: locale),
            URLQueryItem(name: "deskweb_lang", value: language),
            URLQueryItem(name: "deskweb_hour", value: hourCycle == "h12" ? "12" : "24"),
            URLQueryItem(name: "deskweb_temp", value: temperatureUnit == "fahrenheit" ? "f" : "c"),
            URLQueryItem(name: "deskweb_date_style", value: dateStyle),
            URLQueryItem(name: "deskweb_week_start", value: String(firstWeekday)),
        ]
    }

    public static let fallback = FormatSettings().resolved(system: SystemFormat(languages: ["pt-BR"], region: "BR", uses24Hour: true))
}
