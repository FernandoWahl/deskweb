import Foundation

/// De quanto em quanto tempo a foto da tela de bloqueio é refeita.
public enum LockScreenInterval: Int, Codable, CaseIterable, Identifiable {
    case two = 2, five = 5, ten = 10, fifteen = 15

    public var id: Int { rawValue }
    public var seconds: TimeInterval { TimeInterval(rawValue * 60) }
}

/// Ajustes › Tela de bloqueio: uma foto do papel de parede (sem relógio nem dados que mudam a todo instante)
/// vira o papel de parede do macOS, que é o que aparece na tela de bloqueio e na de login.
public struct LockScreenSettings: Codable, Equatable {
    public var enabled: Bool
    public var interval: LockScreenInterval
    /// Refaz a foto quando a proteção de tela começa, a tela apaga ou o Mac bloqueia.
    public var refreshOnLock: Bool

    public init(enabled: Bool = false, interval: LockScreenInterval = .five, refreshOnLock: Bool = true) {
        self.enabled = enabled
        self.interval = interval
        self.refreshOnLock = refreshOnLock
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = LockScreenSettings()
        self.init(
            enabled: (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? base.enabled,
            interval: (try? c.decodeIfPresent(Int.self, forKey: .interval)).flatMap { $0.flatMap(LockScreenInterval.init(rawValue:)) } ?? base.interval,
            refreshOnLock: (try? c.decodeIfPresent(Bool.self, forKey: .refreshOnLock)) ?? base.refreshOnLock
        )
    }
}

/// O que leva a refazer a foto.
public enum LockScreenTrigger: Equatable {
    /// Passou o intervalo dos ajustes.
    case timer
    /// Proteção de tela, tela apagando ou bloqueio.
    case locking
    /// Ligou a função, trocou o papel de parede ou as opções, conectou uma tela.
    case changed
}

/// Estado do Mac que importa para decidir se vale gastar uma foto.
public struct LockScreenConditions: Equatable {
    public var locked: Bool
    public var displaysAsleep: Bool
    /// Modo de Pouca Energia ou bateria abaixo de `EnergySettings.lowBattery`.
    public var saving: Bool

    public init(locked: Bool = false, displaysAsleep: Bool = false, saving: Bool = false) {
        self.locked = locked
        self.displaysAsleep = displaysAsleep
        self.saving = saving
    }
}

public enum LockScreenPolicy {
    /// Pelo intervalo, só com o Mac em uso (ninguém vê a mesa bloqueada) e fora da economia de energia.
    /// No bloqueio, só se o ajuste pedir. Mudanças valem sempre (com a função ligada).
    public static func shouldRefresh(_ trigger: LockScreenTrigger, settings: LockScreenSettings,
                                     conditions: LockScreenConditions) -> Bool {
        guard settings.enabled else { return false }
        switch trigger {
        case .timer: return !conditions.locked && !conditions.displaysAsleep && !conditions.saving
        case .locking: return settings.refreshOnLock
        case .changed: return true
        }
    }
}

/// Miniatura em tons de cinza (um byte por pixel) para comparar duas fotos sem guardar as fotos.
public struct LockScreenThumbnail: Equatable {
    public static let width = 48
    public static let height = 30

    public var pixels: [UInt8]

    public init(pixels: [UInt8]) {
        self.pixels = pixels
    }

    /// Diferença média por pixel (0 a 255) abaixo de `tolerance`: a foto nova não muda nada que se veja.
    public func nearlyEquals(_ other: LockScreenThumbnail, tolerance: Double = 1.5) -> Bool {
        guard pixels.count == other.pixels.count, !pixels.isEmpty else { return false }
        var total = 0
        for i in pixels.indices {
            total += abs(Int(pixels[i]) - Int(other.pixels[i]))
        }
        return Double(total) / Double(pixels.count) < tolerance
    }
}

/// Pasta das fotos (uma por tela, com nome novo a cada troca: o macOS guarda o papel de parede pelo caminho)
/// e do papel de parede que o macOS tinha antes, para voltar quando a função for desligada.
public final class LockScreenImageStore {
    public static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DeskWeb/LockScreen", isDirectory: true)
    }

    public let folder: URL
    private let fileManager = FileManager.default
    private var originalsFile: URL { folder.appendingPathComponent("originals.json") }

    public init(folder: URL = LockScreenImageStore.defaultFolder) {
        self.folder = folder
    }

    /// Grava a foto da tela e apaga as anteriores dela. Devolve o caminho novo.
    @discardableResult
    public func write(_ data: Data, screen: String, date: Date = Date()) throws -> URL {
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let prefix = Self.prefix(for: screen)
        let url = folder.appendingPathComponent("\(prefix)\(Int(date.timeIntervalSince1970 * 1000)).jpg")
        try data.write(to: url, options: .atomic)
        for old in images() where Self.belongs(old, prefix: prefix) && old.lastPathComponent != url.lastPathComponent {
            try? fileManager.removeItem(at: old)
        }
        return url
    }

    /// Foto atual de cada tela (a mais recente, pelo nome).
    public func current(screen: String) -> URL? {
        let prefix = Self.prefix(for: screen)
        return images().filter { Self.belongs($0, prefix: prefix) }.max { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Apaga fotos de telas que não estão em `screens` e sobras de uma troca interrompida.
    public func clean(keeping screens: Set<String>) {
        let keep = Set(screens.compactMap { current(screen: $0)?.lastPathComponent })
        for url in images() where !keep.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
        }
    }

    /// Apaga todas as fotos (função desligada), mantendo a pasta.
    public func removeAll() {
        for url in images() { try? fileManager.removeItem(at: url) }
    }

    public func isOurs(_ url: URL?) -> Bool {
        guard let url else { return false }
        // `/var` e `/private/var` são a mesma pasta: compara com os links resolvidos.
        return url.resolvingSymlinksInPath().deletingLastPathComponent().path == folder.resolvingSymlinksInPath().path
    }

    // MARK: Papel de parede anterior

    public func originals() -> [String: URL] {
        guard let data = try? Data(contentsOf: originalsFile),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return raw.compactMapValues { URL(string: $0) }
    }

    /// Guarda o papel de parede de antes só na primeira vez (e nunca uma foto nossa).
    public func rememberOriginal(_ url: URL?, screen: String) {
        guard let url, !isOurs(url) else { return }
        var all = originals()
        guard all[screen] == nil else { return }
        all[screen] = url
        saveOriginals(all)
    }

    public func forgetOriginals() {
        try? fileManager.removeItem(at: originalsFile)
    }

    private func saveOriginals(_ all: [String: URL]) {
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let raw = all.mapValues(\.absoluteString)
        if let data = try? JSONEncoder().encode(raw) { try? data.write(to: originalsFile, options: .atomic) }
    }

    private func images() -> [URL] {
        ((try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }
    }

    /// `<prefixo><milissegundos>.jpg`: o resto do nome só tem dígitos (uma tela "a" não pega as fotos da "a--b").
    static func belongs(_ url: URL, prefix: String) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent
        guard name.hasPrefix(prefix) else { return false }
        let rest = name.dropFirst(prefix.count)
        return !rest.isEmpty && rest.allSatisfy(\.isASCII) && rest.allSatisfy(\.isNumber)
    }

    /// O id da tela vira parte do nome do arquivo (só letras, números e hífen).
    static func prefix(for screen: String) -> String {
        let safe = screen.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? Character($0) : "_" }
        return String(safe) + "--"
    }
}
