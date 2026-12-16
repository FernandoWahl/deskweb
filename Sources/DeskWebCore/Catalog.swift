import Foundation

/// Um item das galerias unificadas (papéis de parede e widgets): o que está na Galeria, o arquivo local, ou os dois.
/// `entry` nil = um arquivo seu (criado, importado ou que saiu da Galeria).
public struct CatalogItem<Entry, Local>: Identifiable {
    public var id: String
    public var entry: Entry?
    public var local: Local?
    public var status: GalleryStatus

    public init(id: String, entry: Entry?, local: Local?, status: GalleryStatus) {
        self.id = id
        self.entry = entry
        self.local = local
        self.status = status
    }

    public var isMine: Bool { entry == nil }
    public var isInstalled: Bool { local != nil || status.isInstalled }
    public var hasUpdate: Bool { entry != nil && status.hasUpdate }
}

public enum CatalogFilter: CaseIterable, Hashable {
    case all, installed, available, mine, updates
}

public enum Catalog {
    /// Junta a Galeria com os arquivos locais. Os seus vêm primeiro (na ordem recebida), depois a Galeria na ordem dela.
    /// `key`: nome do arquivo local; `origin`: id da Galeria de onde ele veio (nil = seu).
    public static func merge<Entry: Identifiable, Local>(
        entries: [Entry], locals: [Local], key: (Local) -> String, origin: (Local) -> String?,
        status: (Entry) -> GalleryStatus
    ) -> [CatalogItem<Entry, Local>] where Entry.ID == String {
        let ids = Set(entries.map(\.id))
        var fromGallery: [String: Local] = [:]
        var mine: [CatalogItem<Entry, Local>] = []
        for local in locals {
            if let id = origin(local), ids.contains(id), fromGallery[id] == nil {
                fromGallery[id] = local
            } else {
                mine.append(CatalogItem(id: "local:" + key(local), entry: nil, local: local, status: .installed(edited: false)))
            }
        }
        let gallery = entries.map { CatalogItem(id: $0.id, entry: $0, local: fromGallery[$0.id], status: status($0)) }
        return mine + gallery
    }

    public static func filter<Entry, Local>(_ items: [CatalogItem<Entry, Local>], by filter: CatalogFilter) -> [CatalogItem<Entry, Local>] {
        items.filter { keeps($0, filter) }
    }

    public static func counts<Entry, Local>(_ items: [CatalogItem<Entry, Local>]) -> [CatalogFilter: Int] {
        Dictionary(uniqueKeysWithValues: CatalogFilter.allCases.map { filter in (filter, items.filter { keeps($0, filter) }.count) })
    }

    /// Todas as palavras da busca aparecem no texto, sem diferença de acento ou maiúsculas.
    public static func matches(query: String, text: String) -> Bool {
        let fold = { (s: String) in s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }
        let haystack = fold(text)
        return query.split(separator: " ").allSatisfy { haystack.contains(fold(String($0))) }
    }

    private static func keeps<Entry, Local>(_ item: CatalogItem<Entry, Local>, _ filter: CatalogFilter) -> Bool {
        switch filter {
        case .all: return true
        case .installed: return item.isInstalled
        case .available: return !item.isInstalled
        case .mine: return item.isMine
        case .updates: return item.hasUpdate
        }
    }
}
