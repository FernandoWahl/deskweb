import Foundation

/// O que a pessoa escolhe guardar ou restaurar (Ajustes › Backup).
public enum BackupSection: String, Codable, CaseIterable, Identifiable {
    case profiles, wallpapers, widgets, records, settings, accounts

    public var id: String { rawValue }
}

public enum BackupError: Error, Equatable {
    /// Não é um backup do DeskWeb, ou está danificado.
    case invalidFile
    /// Feito por uma versão mais nova do app.
    case newerVersion
    case passwordRequired
    case wrongPassword
    /// As chaves das contas só saem do app criptografadas.
    case accountsNeedPassword
}

/// Uma tela conhecida quando o backup foi feito (as conectadas primeiro, na ordem).
public struct BackupScreen: Codable, Equatable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct BackupProfiles: Codable, Equatable {
    public var profiles: [Profile]
    public var active: String
    public var schedule: ProfileSchedule
    public var screens: [BackupScreen]
    /// Perfil fixo e apelido de cada tela; nil nos backups feitos até a 0.34.
    public var screenProfiles: [String: String]?
    public var aliases: [String: String]?

    public init(profiles: [Profile], active: String, schedule: ProfileSchedule, screens: [BackupScreen],
                screenProfiles: [String: String]? = nil, aliases: [String: String]? = nil) {
        self.profiles = profiles
        self.active = active
        self.schedule = schedule
        self.screens = screens
        self.screenProfiles = screenProfiles
        self.aliases = aliases
    }

    /// Widgets e URLs são gravados pelo id do monitor, que muda de um Mac para outro. Cada tela conectada que o
    /// backup não conhece recebe uma cópia do que estava em uma tela dele que não está aqui, na mesma ordem.
    public func adapted(to connected: [String]) -> BackupProfiles {
        let known = Set(screens.map(\.id))
        let new = connected.filter { !known.contains($0) }
        let free = screens.map(\.id).filter { !connected.contains($0) }
        var copy = self
        for (target, source) in zip(new, free) {
            for index in copy.profiles.indices {
                copy.profiles[index].widgets[target] = copy.profiles[index].widgets[source]
                copy.profiles[index].urls[target] = copy.profiles[index].urls[source]
                copy.profiles[index].contents[target] = copy.profiles[index].contents[source]
            }
            copy.screenProfiles?[target] = screenProfiles?[source]
        }
        return copy
    }
}

public struct BackupSettings: Codable, Equatable {
    public var metrics: SystemSettings
    public var formats: FormatSettings
    public var energy: EnergySettings
    /// Sem o token: ele vale só para o Mac em que foi gerado.
    public var agents: AgentSettings
    public var followsLocation: Bool
    public var checksUpdates: Bool
    public var updatesWallpapers: Bool

    public init(metrics: SystemSettings, formats: FormatSettings, energy: EnergySettings, agents: AgentSettings,
                followsLocation: Bool, checksUpdates: Bool, updatesWallpapers: Bool) {
        self.metrics = metrics
        self.formats = formats
        self.energy = energy
        self.agents = agents
        self.agents.token = ""
        self.followsLocation = followsLocation
        self.checksUpdates = checksUpdates
        self.updatesWallpapers = updatesWallpapers
    }
}

/// Arquivos de uma biblioteca (nome → conteúdo) e o que veio da galeria (versão e SHA-256).
public struct BackupFiles: Equatable {
    public var files: [String: Data]
    public var installs: [GalleryInstall]

    public init(files: [String: Data] = [:], installs: [GalleryInstall] = []) {
        self.files = files
        self.installs = installs
    }
}

/// Conteúdo de um backup; cada parte é nula quando não foi guardada.
public struct Backup: Equatable {
    public var appVersion: String
    public var createdAt: Date
    public var profiles: BackupProfiles?
    public var wallpapers: BackupFiles?
    public var widgets: BackupFiles?
    /// O que os widgets registraram (`WidgetRecords`): chave → texto.
    public var records: [String: String]?
    public var settings: BackupSettings?
    public var accounts: [Account]?

    public init(appVersion: String, createdAt: Date = Date(), profiles: BackupProfiles? = nil, wallpapers: BackupFiles? = nil,
                widgets: BackupFiles? = nil, records: [String: String]? = nil, settings: BackupSettings? = nil, accounts: [Account]? = nil) {
        self.appVersion = appVersion
        self.createdAt = createdAt
        self.profiles = profiles
        self.wallpapers = wallpapers
        self.widgets = widgets
        self.records = records
        self.settings = settings
        self.accounts = accounts
    }

    public var sections: [BackupSection] { BackupSection.allCases.filter(contains) }

    public func contains(_ section: BackupSection) -> Bool {
        switch section {
        case .profiles: return profiles != nil
        case .wallpapers: return wallpapers != nil
        case .widgets: return widgets != nil
        case .records: return records != nil
        case .settings: return settings != nil
        case .accounts: return accounts != nil
        }
    }

    /// Quantos itens há na parte (nil quando não faz sentido contar).
    public func count(_ section: BackupSection) -> Int? {
        switch section {
        case .profiles: return profiles?.profiles.count
        case .wallpapers: return wallpapers?.files.count
        case .widgets: return widgets?.files.count
        case .records: return records?.count
        case .settings: return nil
        case .accounts: return accounts?.count
        }
    }

    /// Só as partes pedidas.
    public func keeping(_ wanted: Set<BackupSection>) -> Backup {
        var copy = self
        if !wanted.contains(.profiles) { copy.profiles = nil }
        if !wanted.contains(.wallpapers) { copy.wallpapers = nil }
        if !wanted.contains(.widgets) { copy.widgets = nil }
        if !wanted.contains(.records) { copy.records = nil }
        if !wanted.contains(.settings) { copy.settings = nil }
        if !wanted.contains(.accounts) { copy.accounts = nil }
        return copy
    }
}

/// Arquivos de uma pasta de widgets ou de papéis de parede.
public enum BackupFolder {
    /// Nome simples (sem pasta), visível e com a extensão da biblioteca: nada do backup grava fora da pasta dela.
    public static func isSafe(_ name: String, extension ext: String) -> Bool {
        name.lowercased().hasSuffix(".\(ext)") && !name.hasPrefix(".") && !name.contains("/") && !name.contains(":") && !name.contains("\0")
    }

    public static func read(_ folder: URL, extension ext: String) throws -> [String: Data] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [:] }
        var result: [String: Data] = [:]
        for url in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        where isSafe(url.lastPathComponent, extension: ext) {
            result[url.lastPathComponent] = try Data(contentsOf: url)
        }
        return result
    }

    /// A pasta fica com exatamente estes arquivos da biblioteca (os de outro tipo não são tocados).
    /// Grava tudo antes de apagar: uma falha no meio não perde arquivo.
    public static func replace(_ folder: URL, extension ext: String, with files: [String: Data]) throws {
        guard files.keys.allSatisfy({ isSafe($0, extension: ext) }) else { throw BackupError.invalidFile }
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, data) in files { try data.write(to: folder.appendingPathComponent(name), options: .atomic) }
        let kept = Set(files.keys.map { $0.lowercased() })
        for url in try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        where isSafe(url.lastPathComponent, extension: ext) && !kept.contains(url.lastPathComponent.lowercased()) {
            try manager.removeItem(at: url)
        }
    }
}
