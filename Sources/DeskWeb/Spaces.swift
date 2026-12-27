import Foundation

// API privada do WindowServer (CoreGraphics/SkyLight). Lê as mesas e muda só as janelas deste app de mesa.
// Usada por yabai, Amethyst etc.
@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

@_silgen_name("CGSCopySpacesForWindows")
private func CGSCopySpacesForWindows(_ connection: Int32, _ mask: Int32, _ windows: CFArray) -> CFArray?

@_silgen_name("CGSMoveWindowsToManagedSpace")
private func CGSMoveWindowsToManagedSpace(_ connection: Int32, _ windows: CFArray, _ space: UInt64)

@_silgen_name("CGSAddWindowsToSpaces")
private func CGSAddWindowsToSpaces(_ connection: Int32, _ windows: CFArray, _ spaces: CFArray)

@_silgen_name("CGSRemoveWindowsFromSpaces")
private func CGSRemoveWindowsFromSpaces(_ connection: Int32, _ windows: CFArray, _ spaces: CFArray)

enum Spaces {
    private static let allSpaces: Int32 = 7

    /// Prende a janela a uma mesa, mesmo fora da vista. False se o macOS ainda não a conhece ou não aceitou.
    static func move(window: Int, to space: Int) -> Bool {
        CGSMoveWindowsToManagedSpace(CGSMainConnectionID(), [window] as CFArray, UInt64(space))
        return spaces(of: window) == [space]
    }

    static func add(window: Int, to spaces: Set<Int>) {
        CGSAddWindowsToSpaces(CGSMainConnectionID(), [window] as CFArray, Array(spaces) as CFArray)
    }

    /// Tira das mesas dadas uma janela que está em todas.
    static func remove(window: Int, from spaces: Set<Int>) -> Bool {
        CGSRemoveWindowsFromSpaces(CGSMainConnectionID(), [window] as CFArray, Array(spaces) as CFArray)
        let now = self.spaces(of: window)
        return !now.isEmpty && now.isDisjoint(with: spaces)
    }

    private static func spaces(of window: Int) -> Set<Int> {
        Set(CGSCopySpacesForWindows(CGSMainConnectionID(), allSpaces, [window] as CFArray) as? [Int] ?? [])
    }

    /// Estado atual dos Spaces por display; vazio se a API não responder.
    static func managedDisplays() -> [[String: Any]] {
        guard let array = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else {
            NSLog("DeskWeb: não foi possível ler os Spaces")
            return []
        }
        return array
    }
}
