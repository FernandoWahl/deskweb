import Foundation

/// Interpreta o retorno de `CGSCopyManagedDisplaySpaces` (API privada, somente leitura).
/// Formato: uma entrada por display com "Display Identifier", "Current Space" e "Spaces".
/// Com "Telas têm Spaces separados" desligado, vem uma entrada só, compartilhada por todas as telas.
public enum SpaceResolver {
    private static let desktopType = 0

    /// Uma mesa da tela, sem contar apps em tela cheia.
    public struct Desktop: Equatable {
        /// "Mesa N" do Mission Control.
        public let index: Int
        /// Continua o mesmo ao reabrir o Mac; `id` pode mudar.
        public let uuid: String
        public let id: Int

        public init(index: Int, uuid: String, id: Int) {
            self.index = index
            self.uuid = uuid
            self.id = id
        }
    }

    public static func desktops(in displays: [[String: Any]], displayUUID: String) -> [Desktop] {
        (entry(in: displays, displayUUID: displayUUID)?["Spaces"] as? [[String: Any]] ?? [])
            .filter { (int($0["type"]) ?? desktopType) == desktopType }
            .enumerated()
            .compactMap { offset, space in
                guard let uuid = space["uuid"] as? String, let id = int(space["ManagedSpaceID"]) else { return nil }
                return Desktop(index: offset + 1, uuid: uuid, id: id)
            }
    }

    private static func entry(in displays: [[String: Any]], displayUUID: String) -> [String: Any]? {
        displays.first {
            ($0["Display Identifier"] as? String)?.caseInsensitiveCompare(displayUUID) == .orderedSame
        } ?? (displays.count == 1 ? displays.first : nil)
    }

    public static func current(in displays: [[String: Any]], displayUUID: String) -> DeskContext.Space? {
        guard let entry = entry(in: displays, displayUUID: displayUUID), let current = entry["Current Space"] as? [String: Any] else { return nil }

        let currentID = int(current["ManagedSpaceID"]) ?? int(current["id64"])
        let fullscreen = (int(current["type"]) ?? desktopType) != desktopType

        var desktopCount = 0
        var index: Int?
        for space in entry["Spaces"] as? [[String: Any]] ?? [] {
            let isDesktop = (int(space["type"]) ?? desktopType) == desktopType
            if isDesktop { desktopCount += 1 }
            if index == nil, currentID != nil, isDesktop, int(space["ManagedSpaceID"]) == currentID {
                index = desktopCount
            }
        }
        return DeskContext.Space(index: index, id: currentID, count: desktopCount, fullscreen: fullscreen)
    }

    private static func int(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue ?? (value as? Int)
    }
}

/// Uma mesa com perfil próprio é tratada como uma tela a mais: o id dela é o da tela seguido do da mesa.
/// Widgets, URLs e conteúdo continuam gravados pelo id da tela, dentro do perfil da mesa.
public enum DeskID {
    private static let separator: Character = "@"

    public static func make(screen: String, desktop: String) -> String { "\(screen)\(separator)\(desktop)" }

    /// A tela de um id, seja ele de tela ou de mesa.
    public static func screen(of id: String) -> String {
        id.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? id
    }

    public static func isDesk(_ id: String) -> Bool { id.contains(separator) }
}
