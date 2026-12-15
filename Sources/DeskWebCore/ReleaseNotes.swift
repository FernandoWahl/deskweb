import Foundation

/// Notas de um release (o Markdown simples que `scripts/release-notes.sh` gera) em blocos para a janela
/// "O que há de novo": títulos `##`, itens `- ` e o resto como parágrafo.
public enum ReleaseNoteBlock: Equatable {
    case heading(String)
    case bullet(String)
    case paragraph(String)
}

public enum ReleaseNotes {
    public static func parse(_ markdown: String) -> [ReleaseNoteBlock] {
        var blocks: [ReleaseNoteBlock] = []
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("#") {
                let text = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                if !text.isEmpty { blocks.append(.heading(text)) }
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(.bullet(String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)))
            } else {
                blocks.append(.paragraph(line))
            }
        }
        return blocks
    }

    /// Endereço do release de uma versão na API do GitHub.
    public static func url(repository: String, version: String) -> URL? {
        URL(string: "https://api.github.com/repos/\(repository)/releases/tags/v\(version)")
    }
}

/// Quando mostrar "O que há de novo": só depois de uma atualização (a versão que roda é maior que a última
/// vista). Na primeira instalação não há o que comparar, e uma versão de desenvolvimento não tem release.
public enum WhatsNewPolicy {
    public static func shouldShow(lastSeen: String?, current: String) -> Bool {
        guard let lastSeen, let seen = AppVersion(lastSeen), let running = AppVersion(current) else { return false }
        return running > seen
    }
}
