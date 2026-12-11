import Foundation

/// O que fica gravado de cada tela já vista: nome para exibir e URL própria (nil = usa a padrão).
public struct ScreenRecord: Codable, Equatable {
    public var name: String
    public var url: String?

    public init(name: String, url: String? = nil) {
        self.name = name
        self.url = url
    }
}

/// Persistência da URL padrão e das URLs por tela, indexadas pelo UUID estável do monitor.
public final class ScreenStore {
    private enum Key {
        static let defaultURL = "defaultURL"
        static let screens = "screens"
        static let enabled = "enabled"
        static let pageSettings = "pageSettings"
        static let systemSettings = "systemSettings"
        static let widgets = "widgets"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var defaultURL: String? {
        get { defaults.string(forKey: Key.defaultURL) }
        set {
            if let value = newValue?.trimmed, !value.isEmpty {
                defaults.set(value, forKey: Key.defaultURL)
            } else {
                defaults.removeObject(forKey: Key.defaultURL)
            }
        }
    }

    /// Papel de parede ligado? Padrão: sim.
    public var isEnabled: Bool {
        get { defaults.object(forKey: Key.enabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.enabled) }
    }

    public var pageSettings: PageSettings {
        get {
            guard let data = defaults.data(forKey: Key.pageSettings) else { return PageSettings() }
            do {
                return try JSONDecoder().decode(PageSettings.self, from: data)
            } catch {
                NSLog("DeskWeb: ajustes da página ilegíveis, usando o padrão: \(error)")
                return PageSettings()
            }
        }
        set {
            do {
                defaults.set(try JSONEncoder().encode(newValue), forKey: Key.pageSettings)
            } catch {
                NSLog("DeskWeb: falha ao gravar ajustes da página: \(error)")
            }
        }
    }

    public var systemSettings: SystemSettings {
        get {
            guard let data = defaults.data(forKey: Key.systemSettings) else { return SystemSettings() }
            do {
                return try JSONDecoder().decode(SystemSettings.self, from: data)
            } catch {
                NSLog("DeskWeb: ajustes de métricas ilegíveis, usando o padrão: \(error)")
                return SystemSettings()
            }
        }
        set {
            do {
                defaults.set(try JSONEncoder().encode(newValue), forKey: Key.systemSettings)
            } catch {
                NSLog("DeskWeb: falha ao gravar ajustes de métricas: \(error)")
            }
        }
    }

    /// Widgets de cada tela, pela mesma chave das URLs.
    public var allWidgets: [String: ScreenWidgets] {
        get {
            guard let data = defaults.data(forKey: Key.widgets) else { return [:] }
            do {
                return try JSONDecoder().decode([String: ScreenWidgets].self, from: data)
            } catch {
                NSLog("DeskWeb: widgets ilegíveis, ignorando: \(error)")
                return [:]
            }
        }
        set {
            do {
                defaults.set(try JSONEncoder().encode(newValue), forKey: Key.widgets)
            } catch {
                NSLog("DeskWeb: falha ao gravar widgets: \(error)")
            }
        }
    }

    public func widgets(for id: String) -> ScreenWidgets {
        allWidgets[id] ?? ScreenWidgets()
    }

    public func setWidgets(_ widgets: ScreenWidgets, for id: String) {
        var all = allWidgets
        all[id] = widgets
        allWidgets = all
    }

    public var records: [String: ScreenRecord] {
        guard let data = defaults.data(forKey: Key.screens) else { return [:] }
        do {
            return try JSONDecoder().decode([String: ScreenRecord].self, from: data)
        } catch {
            NSLog("DeskWeb: configuração de telas ilegível, ignorando: \(error)")
            return [:]
        }
    }

    public func record(for id: String) -> ScreenRecord? {
        records[id]
    }

    /// Registra a tela (ou atualiza o nome) sem mexer na URL já gravada.
    public func register(id: String, name: String) {
        var all = records
        if var existing = all[id] {
            guard existing.name != name else { return }
            existing.name = name
            all[id] = existing
        } else {
            all[id] = ScreenRecord(name: name)
        }
        save(all)
    }

    /// Define a URL própria da tela. Vazio ou nil volta a usar a padrão.
    public func setURL(_ url: String?, for id: String) {
        var all = records
        var record = all[id] ?? ScreenRecord(name: id)
        let value = url?.trimmed
        record.url = (value?.isEmpty ?? true) ? nil : value
        all[id] = record
        save(all)
    }

    /// URL efetiva da tela: a própria, senão a padrão.
    public func effectiveURL(for id: String) -> String? {
        record(for: id)?.url ?? defaultURL
    }

    public func forget(id: String) {
        var all = records
        all[id] = nil
        save(all)
    }

    private func save(_ all: [String: ScreenRecord]) {
        do {
            defaults.set(try JSONEncoder().encode(all), forKey: Key.screens)
        } catch {
            NSLog("DeskWeb: falha ao gravar telas: \(error)")
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
