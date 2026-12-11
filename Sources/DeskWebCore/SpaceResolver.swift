import Foundation

/// Interpreta o retorno de `CGSCopyManagedDisplaySpaces` (API privada, somente leitura).
/// Formato: uma entrada por display com "Display Identifier", "Current Space" e "Spaces".
/// Com "Telas têm Spaces separados" desligado, vem uma entrada só, compartilhada por todas as telas.
public enum SpaceResolver {
    private static let desktopType = 0

    public static func current(in displays: [[String: Any]], displayUUID: String) -> DeskContext.Space? {
        let entry = displays.first {
            ($0["Display Identifier"] as? String)?.caseInsensitiveCompare(displayUUID) == .orderedSame
        } ?? (displays.count == 1 ? displays.first : nil)

        guard let entry, let current = entry["Current Space"] as? [String: Any] else { return nil }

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
