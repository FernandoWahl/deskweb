import AppKit

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// UUID do monitor, estável entre reconexões e reinícios (vem de fabricante, modelo e série).
    var stableID: String {
        guard let displayID else { return "unknown" }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
              let text = CFUUIDCreateString(nil, uuid) as String? else {
            return "display-\(displayID)"
        }
        return text
    }
}
