import CryptoKit
import Foundation

/// O DMG de uma atualização: confere que veio de quem publica o DeskWeb e troca o app (updates.rs, no Windows).
/// `scripts/sign-update.swift` assina; a chave pública vai no Info.plist (`DeskWebUpdateKey`).
public enum UpdatePackage {
    public enum Failure: Error, Equatable {
        case notGenuine
        case cannotOpen
    }

    public static func fileName(version: AppVersion) -> String { "DeskWeb-\(version).dmg" }

    /// O nome entra na assinatura: um instalador antigo, mesmo legítimo, não passa por versão nova.
    static func message(file: String, data: Data) -> Data {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Data("\(file)\n\(hash)\n".utf8)
    }

    public static func verify(file: String, data: Data, signature: String, key: String) throws {
        guard let key = Data(base64Encoded: key).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }),
              let signature = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)),
              key.isValidSignature(signature, for: message(file: file, data: data))
        else { throw Failure.notGenuine }
    }

    /// Troca `target` pelo app do DMG. O novo é copiado inteiro ao lado antes da troca: se algo falhar, fica o de antes.
    public static func install(dmg: URL, over target: URL) throws {
        let files = FileManager.default
        let mount = files.temporaryDirectory.appendingPathComponent("deskweb-\(UUID().uuidString)")
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }
        let staging = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).novo")
        try? files.removeItem(at: staging) // sobra de uma tentativa interrompida
        defer { try? files.removeItem(at: staging) }
        try files.copyItem(at: mount.appendingPathComponent("DeskWeb.app"), to: staging)
        _ = try files.replaceItemAt(target, withItemAt: staging)
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.cannotOpen }
    }
}
