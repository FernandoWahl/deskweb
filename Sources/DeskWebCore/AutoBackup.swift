import Foundation

/// Backup automático (Ajustes › Backup › Automático): um por dia, em uma pasta escolhida. As contas ficam de fora, porque
/// as chaves só saem com senha. Vale para este computador: não vai no backup. No Windows: core/src/auto_backup.rs.
public struct AutoBackup: Codable, Equatable {
    public static let keepRange = 1...30
    /// Depois de uma falha (disco externo desconectado, por exemplo).
    public static let retryAfter: TimeInterval = 15 * 60

    public var enabled = false
    public var folder = ""
    /// Minutos desde a meia-noite.
    public private(set) var time = 12 * 60
    /// Quando o horário mudou depois do último: escolher uma hora que já passou só vale da próxima vez.
    private var timeChanged: Date?
    /// Quantos ficam na pasta.
    public var keep = 2 {
        didSet { keep = min(max(keep, Self.keepRange.lowerBound), Self.keepRange.upperBound) }
    }
    public private(set) var last: Date?
    /// Os que o próprio app fez nesta pasta, do mais antigo ao mais novo: só eles podem ser apagados.
    public private(set) var files: [String] = []

    public init() {}

    /// Pasta de um backup pedido por um agente: a que ele informar vale só para esse; sem ela, a escolhida nos Ajustes.
    public func agentFolder(_ asked: String?) throws -> String {
        guard let asked else {
            guard !folder.isEmpty else {
                throw DeskActionError("No backup folder yet. Ask the user which folder to use and call again with folder.")
            }
            return folder
        }
        let path = asked.hasPrefix("~/") || asked == "~" ? (asked as NSString).expandingTildeInPath : asked
        guard path.hasPrefix("/") else { throw DeskActionError("Use the full path of the folder, not \(asked).") }
        return path
    }

    /// Pasta nova começa do zero, e o que ficou na outra não é mais apagado.
    public mutating func use(folder: String) {
        guard folder != self.folder else { return }
        self.folder = folder
        last = nil
        files = []
    }

    public mutating func use(time: Int, now: Date = Date()) {
        guard time != self.time else { return }
        self.time = time
        timeChanged = now
    }

    /// Já passou do horário e o último é de antes dele. Quem estava desligado ou dormindo faz ao voltar.
    public func isDue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard enabled, !folder.isEmpty else { return false }
        guard let last, last <= now else { return true } // nunca fez, ou o relógio voltou
        let today = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: now) ?? now
        let scheduled = today <= now ? today : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        return max(last, timeChanged ?? last) < scheduled
    }

    /// Nome livre na pasta: outro computador pode usar a mesma. `kind` separa os automáticos dos pedidos por um agente.
    public static func name(_ kind: String = "auto", at date: Date, calendar: Calendar = .current, isTaken: (String) -> Bool) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let base = String(format: "DeskWeb \(kind) %04d-%02d-%02d %02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        let names = sequence(first: 1) { $0 + 1 }.lazy.map { ($0 == 1 ? base : "\(base) (\($0))") + ".\(BackupFile.fileExtension)" }
        return names.first { !isTaken($0) }!
    }

    /// Anota o que acabou de ser feito e apaga os que passaram do limite. `remove` devolve se o arquivo não está mais lá.
    public mutating func finish(_ name: String, at date: Date, remove: (String) -> Bool) {
        last = date
        timeChanged = nil
        files.append(name)
        files = files.dropLast(keep).filter { !remove($0) } + files.suffix(keep)
    }
}
