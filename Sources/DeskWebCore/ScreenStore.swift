import Foundation

/// O que fica gravado de cada tela já vista: nome para exibir e a URL própria no perfil pedido (nil = usa a padrão).
public struct ScreenRecord: Codable, Equatable {
    public var name: String
    public var url: String?

    public init(name: String, url: String? = nil) {
        self.name = name
        self.url = url
    }
}

/// Persistência: perfis (página padrão, widgets e URLs por tela), o perfil ativo e o que vale para o app todo
/// (idioma e formatos, energia, monitoramento, telas conhecidas).
///
/// As funções com `in profileID` leem ou gravam aquele perfil; sem ele (nil), o perfil ativo.
/// Antes dos perfis (até 0.12), página, widgets e URLs ficavam soltos; na primeira leitura viram o perfil
/// "Padrão". As chaves antigas não são apagadas (servem de cópia para voltar a uma versão anterior).
public final class ScreenStore {
    private enum Key {
        static let defaultURL = "defaultURL"         // antigo
        static let screens = "screens"               // nomes das telas (a `url` antiga só é lida na migração)
        static let enabled = "enabled"
        static let pageSettings = "pageSettings"     // antigo
        static let systemSettings = "systemSettings"
        static let widgets = "widgets"               // antigo
        static let profiles = "profiles"
        static let activeProfile = "activeProfile"
        static let formats = "formats"
        static let energy = "energy"
        static let agents = "agents"
        static let accounts = "accounts"             // Ajustes › Contas (valem para todos os perfis)
        static let schedule = "profileSchedule"      // Ajustes › Perfis › Agendar
        static let followsLocation = "followsLocation" // Página padrão › Localização › Usar a localização do Mac
        static let interactionPinned = "interactionPinned" // Geral e Sobre › Manter o modo interação sempre ligado
    }

    private let defaults: UserDefaults
    private var cachedProfiles: [Profile]?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Papel de parede ligado? Padrão: sim.
    public var isEnabled: Bool {
        get { defaults.object(forKey: Key.enabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.enabled) }
    }

    /// Modo interação fixo: a página fica sempre por cima dos ícones e recebe cliques (vale para todos os perfis). Padrão: não.
    public var interactionPinned: Bool {
        get { defaults.object(forKey: Key.interactionPinned) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.interactionPinned) }
    }

    /// Cidade da página e dos papéis de parede segue a Localização do Mac (vale para todos os perfis). Padrão: não.
    public var followsLocation: Bool {
        get { defaults.object(forKey: Key.followsLocation) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.followsLocation) }
    }

    // MARK: - Perfis

    /// Todos os perfis, o Padrão primeiro e os outros na ordem de criação.
    public private(set) var profiles: [Profile] {
        get {
            if let cachedProfiles { return cachedProfiles }
            let loaded = loadProfiles()
            cachedProfiles = loaded
            return loaded
        }
        set {
            var list = newValue
            if !list.contains(where: \.isDefault) { list.insert(Self.emptyDefault(), at: 0) }
            cachedProfiles = list
            write(list, forKey: Key.profiles, what: "perfis")
        }
    }

    public var activeProfileID: String {
        get {
            let id = defaults.string(forKey: Key.activeProfile) ?? Profile.defaultID
            return profiles.contains { $0.id == id } ? id : Profile.defaultID
        }
        set {
            guard profiles.contains(where: { $0.id == newValue }) else { return }
            defaults.set(newValue, forKey: Key.activeProfile)
        }
    }

    public var activeProfile: Profile { profile(activeProfileID) ?? profiles[0] }

    public func profile(_ id: String) -> Profile? {
        profiles.first { $0.id == id }
    }

    /// Muda um perfil (nada acontece se ele não existir).
    public func updateProfile(_ id: String?, _ change: (inout Profile) -> Void) {
        let target = id ?? activeProfileID
        var list = profiles
        guard let index = list.firstIndex(where: { $0.id == target }) else { return }
        change(&list[index])
        list[index].id = target // o id não muda
        profiles = list
    }

    /// Regras de horário que trocam o perfil (Ajustes › Perfis › Agendar).
    public var schedule: ProfileSchedule {
        get { read(ProfileSchedule.self, forKey: Key.schedule, what: "agenda de perfis") ?? ProfileSchedule() }
        set { write(newValue, forKey: Key.schedule, what: "agenda de perfis") }
    }

    /// Contas de serviços (GitHub, GitLab, Kanbanize), com a chave. Nunca vão para a página, o MCP nem exportação.
    public var accounts: [Account] {
        get { read([Account].self, forKey: Key.accounts, what: "contas") ?? [] }
        set { write(newValue, forKey: Key.accounts, what: "contas") }
    }

    public func account(id: String) -> Account? {
        accounts.first { $0.id == id }
    }

    /// Grava (nova ou editada, pelo id).
    public func saveAccount(_ account: Account) {
        var list = accounts
        if let index = list.firstIndex(where: { $0.id == account.id }) { list[index] = account } else { list.append(account) }
        accounts = list
    }

    public func removeAccount(id: String) {
        accounts = accounts.filter { $0.id != id }
    }

    /// Quantos widgets (em todas as telas de todos os perfis) escolheram a conta em alguma opção.
    public func accountUsage(_ id: String) -> Int {
        profiles.reduce(0) { total, profile in
            total + profile.widgets.values.reduce(0) { sum, layer in
                sum + layer.widgets.filter { ($0.options ?? [:]).values.contains(.string(id)) }.count
            }
        }
    }

    /// Usado em alguma tela de algum perfil.
    public func usesWidget(_ widget: String) -> Bool {
        profiles.contains { profile in profile.widgets.values.contains { $0.widgets.contains { $0.widget == widget } } }
    }

    /// Troca o widget de todas as instâncias, em todos os perfis (posição, tamanho e opções ficam). Devolve quantas trocou.
    @discardableResult
    public func replaceWidget(_ old: String, with new: String) -> Int {
        var count = 0
        var list = profiles
        for p in list.indices {
            for screen in list[p].widgets.keys {
                guard var layer = list[p].widgets[screen] else { continue }
                for i in layer.widgets.indices where layer.widgets[i].widget == old {
                    layer.widgets[i].widget = new
                    count += 1
                }
                list[p].widgets[screen] = layer
            }
        }
        if count > 0 { profiles = list }
        return count
    }

    /// Cria um perfil copiando outro (página, widgets e URLs) ou em branco (nil). Fica no fim da lista.
    @discardableResult
    public func createProfile(name: String, symbol: ProfileSymbol, color: ProfileColor, copying source: String?) -> Profile {
        let created: Profile
        if let source, let base = profile(source) {
            created = base.copy(name: name, symbol: symbol, color: color)
        } else {
            created = Profile(name: name, symbol: symbol, color: color)
        }
        profiles = profiles + [created]
        return created
    }

    /// Acrescenta um perfil já montado (temas).
    public func addProfile(_ profile: Profile) {
        profiles = profiles + [profile]
    }

    /// Apaga um perfil. O Padrão não pode ser apagado; apagar o ativo volta para o Padrão.
    @discardableResult
    public func deleteProfile(_ id: String) -> Bool {
        guard id != Profile.defaultID, profiles.contains(where: { $0.id == id }) else { return false }
        let wasActive = activeProfileID == id
        // Quem apontava para ele (reunião "trocar para") volta para "Nada".
        profiles = profiles.filter { $0.id != id }.map { profile in
            var profile = profile
            if profile.meeting.action == .switchProfile, profile.meeting.targetProfile == id {
                profile.meeting = MeetingSettings(calendars: profile.meeting.calendars)
            }
            return profile
        }
        // Regras dele saem; se era o perfil de fora das regras, volta o Padrão.
        var plan = schedule
        if plan.rules.contains(where: { $0.profileID == id }) || plan.wifiRules.contains(where: { $0.profileID == id })
            || plan.fallbackProfile == id {
            plan.rules.removeAll { $0.profileID == id }
            plan.wifiRules.removeAll { $0.profileID == id }
            if plan.fallbackProfile == id { plan.fallbackProfile = Profile.defaultID }
            schedule = plan
        }
        if wasActive { activeProfileID = Profile.defaultID }
        return true
    }

    // MARK: - Backup

    /// Perfis, agenda de troca e telas conhecidas (`connected` primeiro, na ordem das telas).
    public func backupProfiles(connected: [BackupScreen]) -> BackupProfiles {
        let ids = Set(connected.map(\.id))
        let others = screenNames.filter { !ids.contains($0.key) }.map { BackupScreen(id: $0.key, name: $0.value) }
        return BackupProfiles(profiles: profiles, active: activeProfileID, schedule: schedule,
                              screens: connected + others.sorted { ($0.name, $0.id) < ($1.name, $1.id) })
    }

    /// Troca todos os perfis pelos do backup, já ajustados às telas conectadas.
    public func restoreProfiles(_ backup: BackupProfiles, connected: [String]) {
        let adapted = backup.adapted(to: connected)
        profiles = adapted.profiles
        schedule = adapted.schedule
        activeProfileID = profile(adapted.active) == nil ? Profile.defaultID : adapted.active
        for screen in adapted.screens { register(id: screen.id, name: screen.name) }
    }

    // MARK: - Página padrão (do perfil) e o que é global

    /// Ajustes da página do perfil, com idioma e energia (que são do app todo) já preenchidos.
    public func pageSettings(in profileID: String? = nil) -> PageSettings {
        var page = (profileID.flatMap(profile) ?? activeProfile).page
        page.formats = formats
        page.energy = energy
        return page
    }

    /// Grava a página no perfil; idioma e energia vão para os ajustes globais.
    public func setPageSettings(_ page: PageSettings, in profileID: String? = nil) {
        formats = page.formats
        energy = page.energy
        var stored = page
        stored.formats = FormatSettings()
        stored.energy = EnergySettings()
        updateProfile(profileID) { $0.page = stored }
    }

    /// Perfil ativo.
    public var pageSettings: PageSettings {
        get { pageSettings() }
        set { setPageSettings(newValue) }
    }

    public var formats: FormatSettings {
        get { read(FormatSettings.self, forKey: Key.formats, what: "idioma e formatos") ?? legacyPage?.formats ?? FormatSettings() }
        set { write(newValue, forKey: Key.formats, what: "idioma e formatos") }
    }

    public var energy: EnergySettings {
        get { read(EnergySettings.self, forKey: Key.energy, what: "energia") ?? legacyPage?.energy ?? EnergySettings() }
        set { write(newValue, forKey: Key.energy, what: "energia") }
    }

    public var agents: AgentSettings {
        get { read(AgentSettings.self, forKey: Key.agents, what: "agentes") ?? AgentSettings() }
        set { write(newValue, forKey: Key.agents, what: "agentes") }
    }

    public var systemSettings: SystemSettings {
        get { read(SystemSettings.self, forKey: Key.systemSettings, what: "ajustes de métricas") ?? SystemSettings() }
        set { write(newValue, forKey: Key.systemSettings, what: "ajustes de métricas") }
    }

    // MARK: - URLs (do perfil)

    public func defaultURL(in profileID: String? = nil) -> String? {
        (profileID.flatMap(profile) ?? activeProfile).defaultURL
    }

    public func setDefaultURL(_ url: String?, in profileID: String? = nil) {
        updateProfile(profileID) { $0.defaultURL = Self.clean(url) }
    }

    /// Perfil ativo.
    public var defaultURL: String? {
        get { defaultURL() }
        set { setDefaultURL(newValue) }
    }

    /// Telas já vistas, com a URL própria no perfil.
    public func records(in profileID: String? = nil) -> [String: ScreenRecord] {
        let urls = (profileID.flatMap(profile) ?? activeProfile).urls
        var result = screenNames.mapValues { ScreenRecord(name: $0) }
        for (id, url) in urls { result[id, default: ScreenRecord(name: id)].url = url }
        return result
    }

    public var records: [String: ScreenRecord] { records() }

    public func record(for id: String, in profileID: String? = nil) -> ScreenRecord? {
        records(in: profileID)[id]
    }

    /// Registra a tela (ou atualiza o nome) sem mexer nas URLs.
    public func register(id: String, name: String) {
        var names = screenNames
        guard names[id] != name else { return }
        names[id] = name
        screenNames = names
    }

    /// Define a URL própria da tela no perfil. Vazio ou nil volta a usar a padrão.
    public func setURL(_ url: String?, for id: String, in profileID: String? = nil) {
        updateProfile(profileID) { $0.urls[id] = Self.clean(url) }
    }

    /// URL efetiva da tela no perfil: a própria, senão a padrão.
    public func effectiveURL(for id: String, in profileID: String? = nil) -> String? {
        let profile = profileID.flatMap(profile) ?? activeProfile
        return profile.urls[id] ?? profile.defaultURL
    }

    /// Esquece a tela: nome e URLs em todos os perfis.
    public func forget(id: String) {
        var names = screenNames
        names[id] = nil
        screenNames = names
        profiles = profiles.map { var p = $0; p.urls[id] = nil; return p }
    }

    // MARK: - Widgets (do perfil)

    public func allWidgets(in profileID: String? = nil) -> [String: ScreenWidgets] {
        (profileID.flatMap(profile) ?? activeProfile).widgets
    }

    /// Perfil ativo.
    public var allWidgets: [String: ScreenWidgets] { allWidgets() }

    public func widgets(for id: String, in profileID: String? = nil) -> ScreenWidgets {
        allWidgets(in: profileID)[id] ?? ScreenWidgets()
    }

    public func setWidgets(_ widgets: ScreenWidgets, for id: String, in profileID: String? = nil) {
        updateProfile(profileID) { $0.widgets[id] = widgets }
    }

    // MARK: - Gravação

    private var screenNames: [String: String] {
        get { (read([String: ScreenRecord].self, forKey: Key.screens, what: "telas") ?? [:]).mapValues(\.name) }
        set {
            // Mantém a `url` antiga gravada junto do nome: é a cópia para versões sem perfis.
            var all = read([String: ScreenRecord].self, forKey: Key.screens, what: "telas") ?? [:]
            for (id, name) in newValue { all[id, default: ScreenRecord(name: name)].name = name }
            for id in all.keys where newValue[id] == nil { all[id] = nil }
            write(all, forKey: Key.screens, what: "telas")
        }
    }

    /// Lê os perfis; sem nenhum gravado, monta o Padrão a partir da configuração antiga e grava.
    private func loadProfiles() -> [Profile] {
        if let list = read([Profile].self, forKey: Key.profiles, what: "perfis"), !list.isEmpty {
            return list.contains(where: \.isDefault) ? list : [Self.emptyDefault()] + list
        }
        var migrated = Self.emptyDefault()
        migrated.defaultURL = Self.clean(defaults.string(forKey: Key.defaultURL))
        let oldScreens = read([String: ScreenRecord].self, forKey: Key.screens, what: "telas") ?? [:]
        migrated.urls = oldScreens.compactMapValues { Self.clean($0.url) }
        if var page = legacyPage {
            page.formats = FormatSettings()
            page.energy = EnergySettings()
            migrated.page = page
        }
        migrated.widgets = read([String: ScreenWidgets].self, forKey: Key.widgets, what: "widgets") ?? [:]
        // Idioma e energia saem da página antiga para as chaves globais (só se ainda não existirem).
        if defaults.data(forKey: Key.formats) == nil, let legacy = legacyPage { write(legacy.formats, forKey: Key.formats, what: "idioma e formatos") }
        if defaults.data(forKey: Key.energy) == nil, let legacy = legacyPage { write(legacy.energy, forKey: Key.energy, what: "energia") }
        write([migrated], forKey: Key.profiles, what: "perfis")
        return [migrated]
    }

    private var legacyPage: PageSettings? {
        read(PageSettings.self, forKey: Key.pageSettings, what: "ajustes da página")
    }

    private static func emptyDefault() -> Profile {
        Profile(id: Profile.defaultID, name: String(localized: "Padrão", bundle: .ui), symbol: .star, color: .gray)
    }

    private static func clean(_ url: String?) -> String? {
        guard let value = url?.trimmed, !value.isEmpty else { return nil }
        return value
    }

    private func read<T: Decodable>(_ type: T.Type, forKey key: String, what: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            NSLog("DeskWeb: \(what) ilegíveis, usando o padrão: \(error)")
            return nil
        }
    }

    private func write<T: Encodable>(_ value: T, forKey key: String, what: String) {
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            NSLog("DeskWeb: falha ao gravar \(what): \(error)")
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
