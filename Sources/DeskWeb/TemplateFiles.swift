import DeskWebCore
import Foundation

/// Templates da página padrão que vêm dentro do app (`Contents/Resources/templates/<id>/index.html`).
/// São gerados a partir de `web/` pelo `scripts/build-app.sh`.
enum TemplateFiles {
    static func url(for template: PageTemplate) -> URL? {
        switch template {
        case .classic:
            return nil // HTML embutido em Pages.welcome
        case .sky, .panel:
            // Céu e Painel saem do mesmo build: a página escolhe a cena por `settings.template`.
            return Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "templates/sky")
        }
    }
}
