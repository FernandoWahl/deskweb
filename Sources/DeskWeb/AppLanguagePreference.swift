import DeskWebCore
import Foundation

/// Aplica o idioma escolhido em Idioma e formatos: os textos do app trocam na hora (`AppLocalization`) e o
/// `AppleLanguages` do próprio app acompanha, para os textos do macOS (painéis de arquivo, alertas) na
/// próxima abertura.
enum AppLanguagePreference {
    private static let key = "AppleLanguages"

    /// Só os textos do app (ao abrir).
    static func activate(_ formats: FormatSettings) {
        let resolved = formats.resolved(system: .current)
        AppLocalization.use(resolved.language, locale: resolved.locale)
    }

    /// Ao salvar: textos do app e `AppleLanguages`.
    static func apply(_ formats: FormatSettings) {
        activate(formats)
        if let code = formats.language.appleLanguage, formats.language != .system {
            UserDefaults.standard.set([code], forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
