import Foundation

// API privada do WindowServer (CoreGraphics/SkyLight), só leitura. Usada por yabai, Amethyst etc.
@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

enum Spaces {
    /// Estado atual dos Spaces por display; vazio se a API não responder.
    static func managedDisplays() -> [[String: Any]] {
        guard let array = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else {
            NSLog("DeskWeb: não foi possível ler os Spaces")
            return []
        }
        return array
    }
}
