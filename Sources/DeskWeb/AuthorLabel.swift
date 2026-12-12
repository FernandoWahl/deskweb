import DeskWebCore
import SwiftUI

/// "por Fulano · @fulano": o @usuário abre o perfil no GitHub. Sem autor nem GitHub, não mostra nada.
struct AuthorLabel: View {
    let author: String?
    let github: String?

    var body: some View {
        let name = author?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let user = GitHubProfile.username(from: github)
        if name != nil || user != nil {
            HStack(spacing: 4) {
                if let name { Text(String(localized: "por \(name)", bundle: .ui)) }
                if let user, let url = GitHubProfile.url(from: user) {
                    if name != nil { Text(verbatim: "·") }
                    Link(destination: url) {
                        Label {
                            Text(verbatim: "@\(user)")
                        } icon: {
                            Image(systemName: "person.crop.circle")
                        }
                        .labelStyle(.titleAndIcon)
                    }
                    .help(String(localized: "Abrir o perfil no GitHub", bundle: .ui))
                }
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
