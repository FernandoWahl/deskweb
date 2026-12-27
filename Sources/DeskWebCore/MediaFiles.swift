import Foundation

/// Fotos e vídeos do computador usados como fundo. A opção guarda os caminhos dos arquivos e das pastas; a página
/// recebe endereços `deskweb-media://`, que o app só atende para o que está nessa lista.
public enum MediaFiles {
    public static let scheme = "deskweb-media"
    /// Papel de parede da Galeria que mostra fotos e vídeos, e a opção dele com a lista.
    public static let wallpaper = (id: "fotos-e-videos", key: "arquivos")
    static let images: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "avif", "heic"]
    static let videos: Set<String> = ["mp4", "m4v", "mov"]
    public static let extensions = images.union(videos).sorted()
    /// Uma pasta com a vida inteira de fotos não pode deixar a página lenta.
    static let limit = 2000

    public static func isVideo(_ path: String) -> Bool { videos.contains((path as NSString).pathExtension.lowercased()) }

    public static func isMedia(_ path: String) -> Bool {
        isVideo(path) || images.contains((path as NSString).pathExtension.lowercased())
    }

    public static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Os arquivos de `sources` que existem agora, sem repetir. De uma pasta entram os dela, por nome, sem as subpastas.
    public static func expand(_ sources: [String]) -> [String] {
        var seen = Set<String>()
        var files: [String] = []
        for source in sources {
            let folder = isFolder(source)
            guard folder || FileManager.default.fileExists(atPath: source) else { continue }
            for path in folder ? contents(of: source) : [source] where isMedia(path) && seen.insert(path).inserted {
                files.append(path)
                if files.count == limit { return files }
            }
        }
        return files
    }

    /// Pastas já lidas. O contexto da página é montado várias vezes por minuto; a data da pasta muda quando entra ou sai um arquivo.
    private static var read: [String: (date: Date, files: [String])] = [:]
    private static let lock = NSLock()

    private static func contents(of folder: String) -> [String] {
        let date = (try? FileManager.default.attributesOfItem(atPath: folder))?[.modificationDate] as? Date
        lock.lock()
        defer { lock.unlock() }
        if let date, let known = read[folder], known.date == date { return known.files }
        let files = list(folder)
        read[folder] = date.map { ($0, files) }
        return files
    }

    private static func list(_ folder: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] // sem permissão: como vazia
        return names.filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { (folder as NSString).appendingPathComponent($0) }
    }

    public static func url(for path: String) -> String {
        let allowed = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
            .union(CharacterSet(charactersIn: "/-_.~"))
        return "\(scheme)://local" + (path.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
    }

    /// Caminho pedido pela página, só quando é uma foto ou um vídeo de `sources` (ou direto numa pasta deles).
    public static func path(for url: URL, in sources: Set<String>) -> String? {
        let path = url.path
        guard url.scheme == scheme, isMedia(path), !path.components(separatedBy: "/").contains("..") else { return nil }
        return sources.contains(path) || sources.contains((path as NSString).deletingLastPathComponent) ? path : nil
    }

    /// Trecho pedido no cabeçalho `Range` (`bytes=0-99`, `bytes=100-`, `bytes=-50`); nil = não vale para o arquivo.
    public static func range(_ header: String, size: Int) -> ClosedRange<Int>? {
        guard size > 0, header.hasPrefix("bytes=") else { return nil }
        let parts = header.dropFirst("bytes=".count).split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        if parts[0].isEmpty {
            guard let tail = Int(parts[1]), tail > 0 else { return nil }
            return max(0, size - tail)...(size - 1)
        }
        guard let start = Int(parts[0]), start >= 0, start < size else { return nil }
        let end = parts[1].isEmpty ? size - 1 : min(Int(parts[1]) ?? -1, size - 1)
        return end >= start ? start...end : nil
    }

    public static func contentType(_ path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case let other: return "image/\(other)"
        }
    }
}

extension WallpaperManifest {
    /// Caminhos escolhidos nas opções de fotos e vídeos: só eles podem ser lidos pela página.
    public func mediaSources(in chosen: [String: WallpaperOptionValue]?) -> [String] {
        let values = resolve(chosen)
        return options.filter { $0.type == .media }.flatMap { values[$0.key]?.list ?? [] }
    }
}
