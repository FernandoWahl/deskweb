import Foundation

/// Um idioma instalado. Vem de `locales/<código>.json` no repositório, que o build copia para
/// `<código>.lproj/Localizable.strings` dentro do app. As chaves especiais `@language` e `@region`
/// dão o nome do idioma e a região padrão.
public struct LanguagePack: Equatable {
    public let code: String
    public let name: String
    public let region: String
    /// Pasta `.lproj` (e código para `AppleLanguages`).
    public let folder: String
    public let bundle: Bundle?

    public init(code: String, name: String, region: String, folder: String? = nil, bundle: Bundle? = nil) {
        self.code = code
        self.name = name
        self.region = region
        self.folder = folder ?? code
        self.bundle = bundle
    }
}

/// O idioma dos textos do app, trocado na hora (sem reabrir).
/// Swift: `String(localized: "…", bundle: .ui)`. SwiftUI: o `Text("…")` segue o `\.locale` do ambiente
/// (ver `AppLocalization.locale`). As chaves são os textos em português.
public enum AppLocalization {
    /// O português do código: não tem arquivo de tradução, a chave já é o texto.
    public static let sourceCode = "pt"
    static let source = LanguagePack(code: sourceCode, name: "Português (Brasil)", region: "BR", folder: "pt-BR",
                                     bundle: Bundle.main.path(forResource: "pt-BR", ofType: "lproj").flatMap(Bundle.init(path:)))

    public static let didChange = Notification.Name("DeskWebLanguageDidChange")

    /// Idiomas instalados além do português. Público para os testes trocarem.
    public static var packs: [LanguagePack] = discover(in: .main)
    public private(set) static var code = sourceCode
    public private(set) static var locale = Locale(identifier: "pt-BR")
    public private(set) static var bundle: Bundle = source.bundle ?? .main

    public static var codes: [String] { [sourceCode] + packs.map(\.code) }

    public static func pack(_ code: String) -> LanguagePack? {
        code == sourceCode ? source : packs.first { $0.code == code }
    }

    /// Passa a usar o idioma (código de `ResolvedFormat.language`) e avisa quem mostra textos.
    public static func use(_ code: String, locale identifier: String) {
        let pack = pack(code) ?? source
        let changed = pack.code != self.code || identifier != locale.identifier
        self.code = pack.code
        locale = Locale(identifier: identifier)
        bundle = pack.bundle ?? source.bundle ?? .main
        if changed { NotificationCenter.default.post(name: didChange, object: nil) }
    }

    /// Lê as pastas `.lproj` do app que trazem `@language` (as que o build gerou de `locales/`).
    public static func discover(in bundle: Bundle) -> [LanguagePack] {
        guard let root = bundle.resourcePath,
              let names = try? FileManager.default.contentsOfDirectory(atPath: root) else { return [] }
        return names.filter { $0.hasSuffix(".lproj") }.sorted().compactMap { name in
            let folder = String(name.dropLast(".lproj".count))
            guard folder != source.folder, let lproj = Bundle(path: root + "/" + name) else { return nil }
            let read = { (key: String) -> String? in
                let value = lproj.localizedString(forKey: key, value: "\u{0}", table: nil)
                return value == "\u{0}" || value.isEmpty ? nil : value
            }
            guard let languageName = read("@language") else { return nil }
            return LanguagePack(code: folder, name: languageName, region: read("@region") ?? "US", folder: folder, bundle: lproj)
        }
    }
}

public extension Bundle {
    /// Onde `String(localized:, bundle: .ui)` procura o texto no idioma escolhido nos Ajustes.
    static var ui: Bundle { AppLocalization.bundle }
}
