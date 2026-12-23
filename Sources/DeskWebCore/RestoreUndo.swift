import Foundation

/// Cópia do estado de antes da última restauração ("Desfazer restauração"). Guarda as contas sem senha, então
/// tem prazo: some sozinha depois de `lifetime`.
public struct RestoreUndo {
    public static let lifetime: TimeInterval = 7 * 24 * 3600

    public let file: URL

    public init(file: URL) { self.file = file }

    public var exists: Bool { FileManager.default.fileExists(atPath: file.path) }

    public func delete() throws { try FileManager.default.removeItem(at: file) }

    /// Apaga a cópia vencida. Devolve se apagou.
    @discardableResult
    public func purge(now: Date = Date()) throws -> Bool {
        guard exists else { return false }
        let saved = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        guard let saved, now.timeIntervalSince(saved) >= Self.lifetime else { return false }
        try delete()
        return true
    }
}
