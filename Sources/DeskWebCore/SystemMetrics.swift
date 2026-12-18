import Foundation

/// Grupos de métricas que podem ser ligados e desligados nos ajustes.
public enum MetricGroup: String, Codable, CaseIterable, Identifiable {
    case cpu, memory, network, disk, power, gpu, system, activity, docker

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: return String(localized: "CPU", bundle: .ui)
        case .memory: return String(localized: "Memória", bundle: .ui)
        case .network: return String(localized: "Rede", bundle: .ui)
        case .disk: return String(localized: "Disco", bundle: .ui)
        case .power: return String(localized: "Energia", bundle: .ui)
        case .gpu: return String(localized: "GPU", bundle: .ui)
        case .system: return String(localized: "Sistema", bundle: .ui)
        case .activity: return String(localized: "Uso", bundle: .ui)
        case .docker: return "Docker"
        }
    }

    public var summary: String {
        switch self {
        case .cpu: return String(localized: "Uso total e por núcleo, carga média, núcleos e estado térmico", bundle: .ui)
        case .memory: return String(localized: "Usada, total, apps, fixa, comprimida, pressão e swap", bundle: .ui)
        case .network: return String(localized: "Download, upload, online, tipo de conexão, VPN, IP local e sinal do Wi-Fi", bundle: .ui)
        case .disk: return String(localized: "Espaço por volume e leitura/escrita", bundle: .ui)
        case .power: return String(localized: "Bateria, carregando, tomada, tempo restante e Pouca Energia", bundle: .ui)
        case .gpu: return String(localized: "Uso da GPU", bundle: .ui)
        case .system: return String(localized: "Nome do Mac, macOS, modelo, chip, tempo ligado e aparência", bundle: .ui)
        case .activity: return String(localized: "App em primeiro plano, tempo sem uso, volume e mudo", bundle: .ui)
        case .docker: return String(localized: "Containers, imagens, CPU e memória dos containers, saúde e espaço em disco, pelo socket do Docker", bundle: .ui)
        }
    }

    public var symbol: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .network: return "network"
        case .disk: return "internaldrive"
        case .power: return "battery.75percent"
        case .gpu: return "cube.transparent"
        case .system: return "desktopcomputer"
        case .activity: return "hand.point.up.left"
        case .docker: return "shippingbox"
        }
    }
}

public struct CPUMetrics: Codable, Equatable {
    public var usage: Double          // % total (0–100)
    public var user: Double           // % em apps
    public var system: Double         // % no sistema
    public var cores: [Double]        // % por núcleo
    public var load: [Double]         // carga média 1, 5 e 15 min
    public var count: Int
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var thermal: String        // nominal | fair | serious | critical

    public init(usage: Double, user: Double, system: Double, cores: [Double], load: [Double], count: Int,
                performanceCores: Int?, efficiencyCores: Int?, thermal: String) {
        self.usage = usage; self.user = user; self.system = system; self.cores = cores; self.load = load
        self.count = count; self.performanceCores = performanceCores; self.efficiencyCores = efficiencyCores
        self.thermal = thermal
    }
}

public struct MemoryMetrics: Codable, Equatable {
    public var total: UInt64, used: UInt64, app: UInt64, wired: UInt64, compressed: UInt64, free: UInt64
    public var pressure: String       // normal | warning | critical
    public var swapTotal: UInt64, swapUsed: UInt64

    public init(total: UInt64, used: UInt64, app: UInt64, wired: UInt64, compressed: UInt64, free: UInt64,
                pressure: String, swapTotal: UInt64, swapUsed: UInt64) {
        self.total = total; self.used = used; self.app = app; self.wired = wired; self.compressed = compressed
        self.free = free; self.pressure = pressure; self.swapTotal = swapTotal; self.swapUsed = swapUsed
    }
}

public struct WiFiMetrics: Codable, Equatable {
    public var rssi: Int              // dBm
    public var noise: Int             // dBm
    public var txRate: Double         // Mbps

    public init(rssi: Int, noise: Int, txRate: Double) {
        self.rssi = rssi; self.noise = noise; self.txRate = txRate
    }
}

public struct NetworkMetrics: Codable, Equatable {
    public var online: Bool
    public var type: String           // wifi | ethernet | cellular | other | none
    public var expensive: Bool
    public var constrained: Bool
    public var vpn: Bool
    public var localIP: String?
    public var download: Double       // bytes/s
    public var upload: Double         // bytes/s
    public var totalDownload: UInt64  // bytes desde o boot
    public var totalUpload: UInt64
    public var wifi: WiFiMetrics?

    public init(online: Bool, type: String, expensive: Bool, constrained: Bool, vpn: Bool, localIP: String?,
                download: Double, upload: Double, totalDownload: UInt64, totalUpload: UInt64, wifi: WiFiMetrics?) {
        self.online = online; self.type = type; self.expensive = expensive; self.constrained = constrained
        self.vpn = vpn; self.localIP = localIP; self.download = download; self.upload = upload
        self.totalDownload = totalDownload; self.totalUpload = totalUpload; self.wifi = wifi
    }
}

public struct VolumeMetrics: Codable, Equatable {
    public var name: String, path: String, total: UInt64, free: UInt64

    public init(name: String, path: String, total: UInt64, free: UInt64) {
        self.name = name; self.path = path; self.total = total; self.free = free
    }
}

public struct DiskMetrics: Codable, Equatable {
    public var total: UInt64          // volume de inicialização
    public var free: UInt64
    public var used: UInt64
    public var read: Double           // bytes/s, todos os discos
    public var write: Double
    public var volumes: [VolumeMetrics]

    public init(total: UInt64, free: UInt64, used: UInt64, read: Double, write: Double, volumes: [VolumeMetrics]) {
        self.total = total; self.free = free; self.used = used; self.read = read; self.write = write; self.volumes = volumes
    }
}

public struct PowerMetrics: Codable, Equatable {
    public var hasBattery: Bool
    public var percent: Int?
    public var charging: Bool
    public var pluggedIn: Bool
    public var timeRemaining: Int?    // minutos (até esvaziar ou até carregar)
    public var lowPowerMode: Bool

    public init(hasBattery: Bool, percent: Int?, charging: Bool, pluggedIn: Bool, timeRemaining: Int?, lowPowerMode: Bool) {
        self.hasBattery = hasBattery; self.percent = percent; self.charging = charging
        self.pluggedIn = pluggedIn; self.timeRemaining = timeRemaining; self.lowPowerMode = lowPowerMode
    }
}

public struct GPUMetrics: Codable, Equatable {
    public var usage: Double?

    public init(usage: Double?) { self.usage = usage }
}

public struct SystemInfoMetrics: Codable, Equatable {
    public var hostname: String, osVersion: String, model: String, chip: String
    public var uptime: Int            // segundos
    public var bootTime: String       // ISO 8601
    public var appearance: String     // dark | light

    public init(hostname: String, osVersion: String, model: String, chip: String, uptime: Int, bootTime: String, appearance: String) {
        self.hostname = hostname; self.osVersion = osVersion; self.model = model; self.chip = chip
        self.uptime = uptime; self.bootTime = bootTime; self.appearance = appearance
    }
}

public struct ActivityMetrics: Codable, Equatable {
    public var frontApp: String?
    public var frontAppId: String?
    public var idle: Int              // segundos sem teclado/mouse
    public var volume: Int?           // 0–100
    public var muted: Bool?

    public init(frontApp: String?, frontAppId: String?, idle: Int, volume: Int?, muted: Bool?) {
        self.frontApp = frontApp; self.frontAppId = frontAppId; self.idle = idle; self.volume = volume; self.muted = muted
    }
}

/// Uma leitura das métricas; grupos desligados ficam nil (e somem do JSON e da URL).
public struct SystemSnapshot: Codable, Equatable {
    public var cpu: CPUMetrics?
    public var memory: MemoryMetrics?
    public var network: NetworkMetrics?
    public var disk: DiskMetrics?
    public var power: PowerMetrics?
    public var gpu: GPUMetrics?
    public var system: SystemInfoMetrics?
    public var activity: ActivityMetrics?
    public var docker: DockerMetrics?
    public var updatedAt: String?

    public init() {}

    public func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    /// `deskweb_<grupo>_<campo>`: objetos aninhados viram `_`, listas de valores viram "a,b,c",
    /// listas de objetos ficam só no JavaScript, booleanos viram 1/0.
    public var queryItems: [URLQueryItem] {
        guard let data = try? JSONEncoder().encode(self),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var items: [URLQueryItem] = []
        QueryFlattener.flatten(object.filter { $0.key != "updatedAt" }, prefix: "deskweb", into: &items)
        return items.sorted { $0.name < $1.name }
    }
}

public enum QueryFlattener {
    public static func flatten(_ object: [String: Any], prefix: String, into items: inout [URLQueryItem]) {
        for (key, value) in object {
            let name = prefix + "_" + snakeCase(key)
            if let dict = value as? [String: Any] {
                flatten(dict, prefix: name, into: &items)
            } else if let list = value as? [Any] {
                guard !list.contains(where: { $0 is [String: Any] || $0 is [Any] }) else { continue }
                items.append(URLQueryItem(name: name, value: list.map(format).joined(separator: ",")))
            } else {
                items.append(URLQueryItem(name: name, value: format(value)))
            }
        }
    }

    /// camelCase -> snake_case, com siglas como uma palavra: localIP -> local_ip, ipAddress -> ip_address.
    public static func snakeCase(_ key: String) -> String {
        let chars = Array(key)
        var result = ""
        for (i, char) in chars.enumerated() {
            if char.isUppercase, i > 0 {
                let prev = chars[i - 1]
                let nextIsLower = i + 1 < chars.count && chars[i + 1].isLowercase
                if prev.isLowercase || prev.isNumber || (prev.isUppercase && nextIsLower) { result += "_" }
            }
            result += char.lowercased()
        }
        return result
    }

    static func format(_ value: Any) -> String {
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "1" : "0" }
            let double = number.doubleValue
            if double == double.rounded(), abs(double) < 1e15 { return String(Int64(double)) }
            return String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), double)
        }
        return "\(value)"
    }
}

/// Grupos ligados e intervalo de coleta, mais Agenda e Lembretes do Mac (desligados até a pessoa ligar,
/// porque pedem permissão do macOS e são dados pessoais).
public struct SystemSettings: Codable, Equatable {
    public static let intervals: [Double] = [1, 2, 5, 10, 30]

    public var groups: Set<MetricGroup>
    public var interval: Double       // segundos
    public var calendar: Bool
    public var reminders: Bool
    /// "Tocando agora": música ou vídeo de qualquer app, com capa e controles. Desligado até a pessoa ligar.
    public var nowPlaying: Bool

    public init(groups: Set<MetricGroup> = Set(MetricGroup.allCases), interval: Double = 2,
                calendar: Bool = false, reminders: Bool = false, nowPlaying: Bool = false) {
        self.groups = groups
        self.interval = Self.intervals.contains(interval) ? interval : 2
        self.calendar = calendar
        self.reminders = reminders
        self.nowPlaying = nowPlaying
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let names = try c.decodeIfPresent([String].self, forKey: .groups)
        let groups = names.map { Set($0.compactMap(MetricGroup.init(rawValue:))) } ?? Set(MetricGroup.allCases)
        self.init(groups: groups, interval: try c.decodeIfPresent(Double.self, forKey: .interval) ?? 2,
                  calendar: try c.decodeIfPresent(Bool.self, forKey: .calendar) ?? false,
                  reminders: try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? false,
                  nowPlaying: try c.decodeIfPresent(Bool.self, forKey: .nowPlaying) ?? false)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(groups.map(\.rawValue).sorted(), forKey: .groups)
        try c.encode(interval, forKey: .interval)
        try c.encode(calendar, forKey: .calendar)
        try c.encode(reminders, forKey: .reminders)
        try c.encode(nowPlaying, forKey: .nowPlaying)
    }

    private enum CodingKeys: String, CodingKey { case groups, interval, calendar, reminders, nowPlaying }
}

// MARK: - Cálculos a partir de contadores

/// Ticks acumulados de um núcleo (contadores de 32 bits que podem dar a volta).
public struct CPUTicks: Equatable {
    public var user: UInt32, system: UInt32, idle: UInt32, nice: UInt32

    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }

    /// % de uso entre duas leituras: (total, apps, sistema).
    public static func usage(from old: CPUTicks, to new: CPUTicks) -> (total: Double, user: Double, system: Double) {
        let user = Double(new.user &- old.user) + Double(new.nice &- old.nice)
        let system = Double(new.system &- old.system)
        let idle = Double(new.idle &- old.idle)
        let all = user + system + idle
        guard all > 0 else { return (0, 0, 0) }
        return ((user + system) / all * 100, user / all * 100, system / all * 100)
    }
}

/// Taxa por segundo a partir de um contador crescente (bytes da rede ou do disco).
public struct RateMeter {
    private var last: (value: UInt64, time: TimeInterval)?

    public init() {}

    public mutating func rate(value: UInt64, time: TimeInterval) -> Double {
        defer { last = (value, time) }
        guard let last, time > last.time, value >= last.value else { return 0 } // 1ª leitura ou contador zerado
        return Double(value - last.value) / (time - last.time)
    }
}
