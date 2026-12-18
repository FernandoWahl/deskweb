import Foundation

/// Atalho na mesa: um app, uma pasta ou um arquivo do Mac, guardado na grade como um widget embutido
/// (`widget` = `deskweb.app`, `deskweb.folder` ou `deskweb.file`, caminho em `options.path`).
public enum DeskShortcut {
    public enum Kind: String, Codable, CaseIterable {
        case app, folder, file

        /// Id do "widget" na disposição.
        public var widget: String { "deskweb.\(rawValue)" }
    }

    /// Tamanhos que um atalho aceita: de 1 × 1 a 2 × 2 quadros.
    public static let spec = WidgetSpec(title: "", symbol: "app", defaultSize: WidgetSize(w: 1, h: 1),
                                        minSize: WidgetSize(w: 1, h: 1), maxSize: WidgetSize(w: 2, h: 2))

    public static func kind(of widget: String) -> Kind? {
        Kind.allCases.first { $0.widget == widget }
    }

    public static func isShortcut(_ widget: String) -> Bool { kind(of: widget) != nil }

    /// Tipo pelo caminho: pacote `.app` é app, outra pasta é pasta, o resto é arquivo.
    public static func kind(path: String, isDirectory: Bool) -> Kind {
        if path.lowercased().hasSuffix(".app") { return .app }
        return isDirectory ? .folder : .file
    }

    public static func placement(path: String, kind: Kind, x: Int, y: Int) -> WidgetPlacement {
        WidgetPlacement(widget: kind.widget, x: x, y: y, w: 1, h: 1, options: ["path": .string(path)])
    }

    /// Caminho guardado no atalho (nil se não é atalho ou se falta o caminho).
    public static func path(of item: WidgetPlacement) -> String? {
        guard isShortcut(item.widget), let path = item.options?["path"]?.string, !path.isEmpty else { return nil }
        return path
    }

    /// Nome mostrado: o do arquivo, sem `.app`.
    public static func name(path: String) -> String {
        let last = URL(fileURLWithPath: path).lastPathComponent
        return last.lowercased().hasSuffix(".app") ? String(last.dropLast(4)) : last
    }
}

/// O que a página recebe de cada atalho para desenhá-lo.
public struct ShortcutTile: Codable, Equatable {
    public var kind: DeskShortcut.Kind
    public var name: String
    /// Ícone do Finder como `data:image/png;base64,...` (nil se o caminho não existe mais).
    public var icon: String?
    /// O caminho não existe mais (app apagado, pasta movida...).
    public var missing: Bool

    public init(kind: DeskShortcut.Kind, name: String, icon: String?, missing: Bool) {
        self.kind = kind
        self.name = name
        self.icon = icon
        self.missing = missing
    }
}

/// Links que a página padrão pode abrir fora do DeskWeb (`deskweb.open`, `<a target="_blank">`).
public enum ExternalLink {
    public static let schemes: Set<String> = ["http", "https", "mailto", "tel", "x-apple.systempreferences", "ical", "x-apple-reminderkit", "message"]

    /// URL aceita (esquema da lista, até 4 KB), ou nil.
    public static func url(_ text: String) -> URL? {
        guard text.count <= 4096, let url = URL(string: text.trimmingCharacters(in: .whitespaces)),
              let scheme = url.scheme?.lowercased(), schemes.contains(scheme) else { return nil }
        return url
    }

    /// Id de app (`com.apple.ActivityMonitor`): letras, números, ponto e hífen.
    public static func bundleID(_ text: String) -> String? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        guard (3...200).contains(text.count), text.contains("."),
              text.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return text
    }
}
