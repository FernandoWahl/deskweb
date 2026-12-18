import Foundation

/// O que está tocando no Mac (música ou vídeo, de qualquer app), como a página recebe em `window.deskweb.nowPlaying`.
/// Vem do ajudante NowPlayingBridge (MediaRemote, o mesmo do widget Tocando da Central de Controle).
/// A posição não é mandada a cada segundo: a página calcula com `elapsed + (agora − elapsedAt) × rate`.
public struct NowPlaying: Codable, Equatable {
    public enum Kind: String, Codable {
        case music, video
    }

    public struct App: Codable, Equatable {
        public var name: String
        public var bundleId: String?

        public init(name: String, bundleId: String?) {
            self.name = name
            self.bundleId = bundleId
        }
    }

    public var app: App?
    public var title: String?
    public var artist: String?
    public var album: String?
    /// Dedução pelo app e pelo formato da capa (o macOS não diz).
    public var kind: Kind
    public var playing: Bool
    /// 1 tocando, 0 em pausa (pode ser 2 no vídeo acelerado).
    public var rate: Double
    /// Segundos; nil em transmissão ao vivo.
    public var duration: Double?
    /// Posição em segundos no momento `elapsedAt`.
    public var elapsed: Double?
    /// Momento da leitura de `elapsed`, em milissegundos desde 1970 (como `Date.now()` no JavaScript).
    public var elapsedAt: Double?
    /// Capa em JPEG (`data:image/jpeg;base64,...`, até 320 px); nil sem capa.
    public var artwork: String?
    public var artworkWidth: Double?
    public var artworkHeight: Double?

    public init(app: App? = nil, title: String? = nil, artist: String? = nil, album: String? = nil, kind: Kind = .music,
                playing: Bool = false, rate: Double = 0, duration: Double? = nil, elapsed: Double? = nil,
                elapsedAt: Double? = nil, artwork: String? = nil, artworkWidth: Double? = nil, artworkHeight: Double? = nil) {
        self.app = app
        self.title = title
        self.artist = artist
        self.album = album
        self.kind = kind
        self.playing = playing
        self.rate = rate
        self.duration = duration
        self.elapsed = elapsed
        self.elapsedAt = elapsedAt
        self.artwork = artwork
        self.artworkWidth = artworkWidth
        self.artworkHeight = artworkHeight
    }

    /// Posição agora, sem passar da duração.
    public func position(at date: Date = Date()) -> Double? {
        guard let elapsed else { return nil }
        let since = elapsedAt.map { max(0, date.timeIntervalSince1970 - $0 / 1000) } ?? 0
        let now = elapsed + (playing ? since * rate : 0)
        return duration.map { min(now, $0) } ?? now
    }

    /// Apps em que o que toca quase sempre é vídeo (navegadores e players).
    static let videoApps: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser",
        "company.thebrowser.Browser", "company.thebrowser.dia", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
        "com.colliderli.iina", "org.videolan.vlc", "com.apple.QuickTimePlayerX", "com.apple.TV",
    ]

    /// Vídeo se o app é navegador ou player, ou se a capa não é quadrada (miniatura de vídeo); senão, música.
    public static func kind(bundleId: String?, artworkWidth: Double?, artworkHeight: Double?) -> Kind {
        if let bundleId, videoApps.contains(bundleId) { return .video }
        if let w = artworkWidth, let h = artworkHeight, w > 0, h > 0, abs(w / h - 1) > 0.1 { return .video }
        return .music
    }
}

/// Comando para o app que está tocando (`deskweb.media(...)` na página).
public enum NowPlayingCommand: Equatable {
    case play, pause, toggle, next, previous
    /// Ir para a posição, em segundos.
    case seek(Double)

    /// A linha que o ajudante entende no stdin.
    public var line: String {
        switch self {
        case .play: return "play"
        case .pause: return "pause"
        case .toggle: return "toggle"
        case .next: return "next"
        case .previous: return "previous"
        case .seek(let position): return String(format: "seek %.3f", locale: Locale(identifier: "en_US_POSIX"), position)
        }
    }

    /// `action` como a página manda; `seek` precisa de `position` válida.
    public init?(action: String, position: Double? = nil) {
        switch action {
        case "play": self = .play
        case "pause": self = .pause
        case "toggle": self = .toggle
        case "next": self = .next
        case "previous": self = .previous
        case "seek":
            guard let position, position.isFinite, position >= 0 else { return nil }
            self = .seek(position)
        default: return nil
        }
    }
}

/// Lê as linhas de JSON do ajudante e guarda o estado, com a última capa (que só vem quando muda).
public struct NowPlayingReader {
    public enum Event: Equatable {
        case ready
        /// Novo estado; nil quando nada está tocando.
        case state(NowPlaying?)
        case command(name: String, ok: Bool)
        case error(String)
    }

    private var artworkKey: String?
    /// Item (faixa ou vídeo) dono da capa guardada.
    private var artworkItem: String?
    private var artwork: (data: String, width: Double?, height: Double?)?

    public init() {}

    public mutating func read(_ line: String) -> Event? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else { return nil }
        switch type {
        case "ready":
            return .ready
        case "command":
            return .command(name: object["command"] as? String ?? "", ok: object["ok"] as? Bool ?? false)
        case "error":
            return .error(object["message"] as? String ?? "")
        case "state":
            return .state(state(from: object))
        default:
            return nil
        }
    }

    private mutating func state(from object: [String: Any]) -> NowPlaying? {
        if object["empty"] as? Bool == true { return nil }
        let text = { (key: String) -> String? in (object[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        let number = { (key: String) -> Double? in (object[key] as? NSNumber)?.doubleValue.isFinite == true ? (object[key] as? NSNumber)?.doubleValue : nil }

        let title = text("title")
        let appName = text("appName")
        // Troca de app: por um instante não há título nem app. Isso conta como "nada tocando".
        if title == nil && appName == nil { return nil }
        let bundleId = text("bundleId")
        let item = text("itemId") ?? title
        let key = text("artworkKey")
        if let encoded = text("artwork") {
            artworkKey = key
            artworkItem = item
            artwork = (encoded, number("artworkWidth"), number("artworkHeight"))
        }
        // A capa vale se é a mesma que já veio, ou se a leitura veio sem capa mas o item é o mesmo
        // (o MediaRemote às vezes manda o aviso sem os bytes da capa).
        let sameArtwork = key != nil && key == artworkKey
        let sameItemWithoutArtwork = key == nil && item != nil && item == artworkItem
        let cover = sameArtwork || sameItemWithoutArtwork ? artwork : nil
        let playing = (object["playing"] as? NSNumber)?.boolValue ?? false
        let duration = number("duration").flatMap { $0 > 0 ? $0 : nil }
        return NowPlaying(
            app: appName.map { NowPlaying.App(name: $0, bundleId: bundleId) },
            title: title,
            artist: text("artist"),
            album: text("album"),
            kind: NowPlaying.kind(bundleId: bundleId, artworkWidth: cover?.width, artworkHeight: cover?.height),
            playing: playing,
            rate: number("rate") ?? (playing ? 1 : 0),
            duration: duration,
            elapsed: number("elapsed"),
            elapsedAt: number("timestamp").map { $0 * 1000 },
            artwork: cover.map { "data:image/jpeg;base64," + $0.data },
            artworkWidth: cover?.width,
            artworkHeight: cover?.height
        )
    }
}
