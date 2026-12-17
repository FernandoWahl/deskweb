import Foundation

// MARK: - Dados entregues à página (system.docker)

/// Resumo do Docker Engine local, lido pelo socket da API (só leitura).
public struct DockerMetrics: Codable, Equatable {
    /// O Engine respondeu. Falso com o Docker parado ou sem socket: os números ficam zerados.
    public var available: Bool
    public var version: String?       // versão do Engine, ex.: 29.1.3
    public var engine: String?        // Docker Desktop, OrbStack, Ubuntu…
    public var total: Int             // containers
    public var running: Int
    public var paused: Int
    public var stopped: Int
    public var unhealthy: Int         // healthcheck falhando
    public var images: Int
    public var volumes: Int?          // só depois da leitura de espaço
    public var cpus: Int?             // núcleos da VM do Docker
    public var memoryTotal: UInt64?   // memória da VM do Docker (bytes)
    public var cpu: Double            // % somado dos containers rodando (100 = um núcleo, como o docker stats)
    public var memory: UInt64         // memória somada dos containers rodando (bytes)
    public var storage: DockerStorage?
    public var containers: [DockerContainer]

    public init(available: Bool, version: String? = nil, engine: String? = nil, total: Int = 0, running: Int = 0,
                paused: Int = 0, stopped: Int = 0, unhealthy: Int = 0, images: Int = 0, volumes: Int? = nil,
                cpus: Int? = nil, memoryTotal: UInt64? = nil, cpu: Double = 0, memory: UInt64 = 0,
                storage: DockerStorage? = nil, containers: [DockerContainer] = []) {
        self.available = available; self.version = version; self.engine = engine; self.total = total
        self.running = running; self.paused = paused; self.stopped = stopped; self.unhealthy = unhealthy
        self.images = images; self.volumes = volumes; self.cpus = cpus; self.memoryTotal = memoryTotal
        self.cpu = cpu; self.memory = memory; self.storage = storage; self.containers = containers
    }

    public static let unavailable = DockerMetrics(available: false)
}

/// Espaço em disco usado pelo Docker (bytes), como no `docker system df`.
public struct DockerStorage: Codable, Equatable {
    public var images: UInt64
    public var containers: UInt64
    public var volumes: UInt64
    public var buildCache: UInt64
    public var total: UInt64
    /// O que um `docker system prune` (com imagens e volumes sem uso) poderia liberar.
    public var reclaimable: UInt64

    public init(images: UInt64, containers: UInt64, volumes: UInt64, buildCache: UInt64, reclaimable: UInt64) {
        self.images = images; self.containers = containers; self.volumes = volumes; self.buildCache = buildCache
        self.total = images + containers + volumes + buildCache
        self.reclaimable = reclaimable
    }
}

public struct DockerContainer: Codable, Equatable {
    public var id: String             // 12 primeiros caracteres
    public var name: String
    public var image: String
    public var state: String          // running | paused | exited | created | restarting | removing | dead
    public var status: String         // texto do Docker, ex.: "Up 2 hours (healthy)"
    public var health: String?        // healthy | unhealthy | starting
    public var project: String?       // projeto do Docker Compose
    public var created: Int           // Unix, segundos
    public var ports: [String]        // publicadas, ex.: "8080:80/tcp"
    // Só nos containers rodando:
    public var cpu: Double?           // % (100 = um núcleo)
    public var memory: UInt64?
    public var memoryLimit: UInt64?
    public var networkRx: UInt64?
    public var networkTx: UInt64?
    public var blockRead: UInt64?
    public var blockWrite: UInt64?
    public var pids: Int?

    public init(id: String, name: String, image: String, state: String, status: String, health: String? = nil,
                project: String? = nil, created: Int = 0, ports: [String] = []) {
        self.id = id; self.name = name; self.image = image; self.state = state; self.status = status
        self.health = health; self.project = project; self.created = created; self.ports = ports
    }

    public mutating func apply(_ stats: DockerStats, cpu: Double?) {
        self.cpu = cpu
        memory = stats.memory; memoryLimit = stats.memoryLimit
        networkRx = stats.networkRx; networkTx = stats.networkTx
        blockRead = stats.blockRead; blockWrite = stats.blockWrite
        pids = stats.pids
    }
}

// MARK: - Leituras cruas da API

public struct DockerInfo: Equatable {
    public var total = 0, running = 0, paused = 0, stopped = 0, images = 0
    public var cpus: Int?
    public var memoryTotal: UInt64?
    public var version: String?
    public var engine: String?
}

/// Contadores de CPU de uma leitura (nanossegundos acumulados).
public struct DockerCPUSample: Equatable {
    public var total: UInt64          // cpu_usage.total_usage
    public var system: UInt64         // system_cpu_usage
    public var online: Int            // online_cpus

    public init(total: UInt64, system: UInt64, online: Int) {
        self.total = total; self.system = system; self.online = online
    }

    /// % entre duas leituras, como o `docker stats` (100 = um núcleo). Nil sem intervalo válido.
    public static func usage(from old: DockerCPUSample, to new: DockerCPUSample) -> Double? {
        guard new.system > old.system, new.total >= old.total else { return nil }
        let cores = Double(max(new.online, 1))
        return Double(new.total - old.total) / Double(new.system - old.system) * cores * 100
    }
}

public struct DockerStats: Equatable {
    public var cpu: DockerCPUSample?
    public var previousCPU: DockerCPUSample?   // precpu_stats (vazio no one-shot)
    public var memory: UInt64?
    public var memoryLimit: UInt64?
    public var networkRx: UInt64?
    public var networkTx: UInt64?
    public var blockRead: UInt64?
    public var blockWrite: UInt64?
    public var pids: Int?
}

public struct DockerDiskUsage: Equatable {
    public var storage: DockerStorage
    public var volumes: Int
}

public enum DockerError: Error, Equatable {
    case invalidResponse
    case status(Int)
    case invalidJSON
}

// MARK: - HTTP pelo socket

public enum DockerHTTP {
    /// Pedido GET completo. HTTP/1.1 com `Connection: close`: o Engine fecha ao terminar.
    /// Não feche o envio antes da resposta: o Docker Desktop responde 500.
    public static func request(path: String) -> Data {
        Data("GET \(path) HTTP/1.1\r\nHost: docker\r\nUser-Agent: DeskWeb\r\nAccept: application/json\r\nConnection: close\r\n\r\n".utf8)
    }

    /// Corpo de uma resposta inteira (cabeçalho + corpo), com `Transfer-Encoding: chunked` decodificado.
    public static func body(from response: Data) throws -> Data {
        guard let split = response.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: response[response.startIndex..<split.lowerBound], encoding: .utf8) else {
            throw DockerError.invalidResponse
        }
        let lines = head.components(separatedBy: "\r\n")
        let statusParts = lines.first?.split(separator: " ") ?? []
        guard statusParts.count >= 2, let code = Int(statusParts[1]) else { throw DockerError.invalidResponse }
        guard (200..<300).contains(code) else { throw DockerError.status(code) }
        let chunked = lines.dropFirst().contains {
            let lower = $0.lowercased()
            return lower.hasPrefix("transfer-encoding:") && lower.contains("chunked")
        }
        let raw = Data(response[split.upperBound...])
        return chunked ? try dechunk(raw) : raw
    }

    static func dechunk(_ data: Data) throws -> Data {
        var output = Data()
        var index = data.startIndex
        let crlf = Data("\r\n".utf8)
        while index < data.endIndex {
            guard let lineEnd = data.range(of: crlf, in: index..<data.endIndex),
                  let sizeLine = String(data: data[index..<lineEnd.lowerBound], encoding: .utf8),
                  let size = Int(sizeLine.split(separator: ";").first?.trimmingCharacters(in: .whitespaces) ?? "", radix: 16) else {
                throw DockerError.invalidResponse
            }
            if size == 0 { return output }
            let start = lineEnd.upperBound
            guard let end = data.index(start, offsetBy: size, limitedBy: data.endIndex) else { throw DockerError.invalidResponse }
            output.append(data[start..<end])
            index = min(data.index(end, offsetBy: 2, limitedBy: data.endIndex) ?? data.endIndex, data.endIndex)
        }
        return output
    }
}

// MARK: - Onde procurar o socket

public enum DockerSocket {
    /// Caminhos conhecidos, na ordem de preferência. `DOCKER_HOST=unix://…` vem primeiro.
    public static func candidates(home: String, environment: [String: String]) -> [String] {
        var paths: [String] = []
        if let host = environment["DOCKER_HOST"], host.hasPrefix("unix://") {
            paths.append(String(host.dropFirst("unix://".count)))
        }
        paths += [
            home + "/.docker/run/docker.sock",                              // Docker Desktop
            "/var/run/docker.sock",
            home + "/.orbstack/run/docker.sock",                            // OrbStack
            home + "/.colima/default/docker.sock",                          // Colima
            home + "/.colima/docker.sock",
            home + "/.rd/docker.sock",                                      // Rancher Desktop
            home + "/.local/share/containers/podman/machine/podman.sock",  // Podman
        ]
        var seen = Set<String>()
        return paths.filter { seen.insert($0).inserted }
    }
}

// MARK: - JSON da API → dados

public enum DockerParser {
    private static func object(_ data: Data) throws -> [String: Any] {
        guard let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw DockerError.invalidJSON }
        return value
    }

    private static func int(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }

    private static func uint(_ value: Any?) -> UInt64? {
        guard let number = value as? NSNumber else { return nil }
        return number.int64Value < 0 ? nil : number.uint64Value
    }

    /// `GET /info`
    public static func info(_ data: Data) throws -> DockerInfo {
        let o = try object(data)
        var info = DockerInfo()
        info.total = int(o["Containers"]) ?? 0
        info.running = int(o["ContainersRunning"]) ?? 0
        info.paused = int(o["ContainersPaused"]) ?? 0
        info.stopped = int(o["ContainersStopped"]) ?? 0
        info.images = int(o["Images"]) ?? 0
        info.cpus = int(o["NCPU"])
        info.memoryTotal = uint(o["MemTotal"])
        info.version = o["ServerVersion"] as? String
        info.engine = o["OperatingSystem"] as? String
        return info
    }

    /// `GET /containers/json?all=1`: rodando primeiro, depois por nome.
    public static func containers(_ data: Data) throws -> [DockerContainer] {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw DockerError.invalidJSON }
        return list.map(container).sorted {
            let a = $0.state == "running", b = $1.state == "running"
            return a != b ? a : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private static func container(_ o: [String: Any]) -> DockerContainer {
        let id = (o["Id"] as? String) ?? ""
        let names = (o["Names"] as? [String]) ?? []
        let name = names.first.map { $0.hasPrefix("/") ? String($0.dropFirst()) : $0 } ?? String(id.prefix(12))
        let status = (o["Status"] as? String) ?? ""
        let labels = (o["Labels"] as? [String: String]) ?? [:]
        let healthObject = (o["Health"] as? [String: Any])?["Status"] as? String
        return DockerContainer(
            id: String(id.prefix(12)), name: name, image: (o["Image"] as? String) ?? "",
            state: (o["State"] as? String) ?? "", status: status,
            health: health(object: healthObject, status: status),
            project: labels["com.docker.compose.project"],
            created: int(o["Created"]) ?? 0,
            ports: ports((o["Ports"] as? [[String: Any]]) ?? []))
    }

    /// O campo `Health` só existe nas APIs novas; nas antigas o estado vem no texto do status.
    static func health(object: String?, status: String) -> String? {
        if let object, !object.isEmpty, object != "none" { return object }
        if status.contains("(unhealthy)") { return "unhealthy" }
        if status.contains("(healthy)") { return "healthy" }
        if status.contains("(health: starting)") { return "starting" }
        return nil
    }

    /// Só as publicadas no Mac, sem repetir IPv4/IPv6: "8080:80/tcp".
    static func ports(_ list: [[String: Any]]) -> [String] {
        var seen = Set<String>()
        return list.compactMap { port -> String? in
            guard let publicPort = int(port["PublicPort"]), let privatePort = int(port["PrivatePort"]) else { return nil }
            let text = "\(publicPort):\(privatePort)/\((port["Type"] as? String) ?? "tcp")"
            return seen.insert(text).inserted ? text : nil
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// `GET /containers/{id}/stats?stream=false&one-shot=true`
    public static func stats(_ data: Data) throws -> DockerStats {
        let o = try object(data)
        var stats = DockerStats()
        stats.cpu = cpuSample(o["cpu_stats"])
        stats.previousCPU = cpuSample(o["precpu_stats"])
        if let memory = o["memory_stats"] as? [String: Any], let usage = uint(memory["usage"]) {
            // Como o docker stats: sem o cache de arquivos inativo (cgroup v2: inactive_file; v1: total_inactive_file).
            let detail = (memory["stats"] as? [String: Any]) ?? [:]
            let cache = uint(detail["inactive_file"]) ?? uint(detail["total_inactive_file"]) ?? 0
            stats.memory = cache < usage ? usage - cache : usage
            stats.memoryLimit = uint(memory["limit"])
        }
        if let networks = o["networks"] as? [String: [String: Any]] {
            stats.networkRx = networks.values.reduce(0) { $0 + (uint($1["rx_bytes"]) ?? 0) }
            stats.networkTx = networks.values.reduce(0) { $0 + (uint($1["tx_bytes"]) ?? 0) }
        }
        if let io = (o["blkio_stats"] as? [String: Any])?["io_service_bytes_recursive"] as? [[String: Any]] {
            let total = { (op: String) in io.filter { ($0["op"] as? String)?.lowercased() == op }.reduce(UInt64(0)) { $0 + (uint($1["value"]) ?? 0) } }
            stats.blockRead = total("read")
            stats.blockWrite = total("write")
        }
        stats.pids = int((o["pids_stats"] as? [String: Any])?["current"])
        return stats
    }

    private static func cpuSample(_ value: Any?) -> DockerCPUSample? {
        guard let o = value as? [String: Any],
              let total = uint((o["cpu_usage"] as? [String: Any])?["total_usage"]),
              let system = uint(o["system_cpu_usage"]), system > 0 else { return nil }
        let online = int(o["online_cpus"]) ?? ((o["cpu_usage"] as? [String: Any])?["percpu_usage"] as? [Any])?.count ?? 1
        return DockerCPUSample(total: total, system: system, online: online)
    }

    /// `GET /system/df`. Usa os resumos `*Usage` das APIs novas; nas antigas, soma as listas.
    public static func diskUsage(_ data: Data) throws -> DockerDiskUsage {
        let o = try object(data)
        let images = (o["Images"] as? [[String: Any]]) ?? []
        let containers = (o["Containers"] as? [[String: Any]]) ?? []
        let volumes = (o["Volumes"] as? [[String: Any]]) ?? []
        let cache = (o["BuildCache"] as? [[String: Any]]) ?? []

        func summary(_ key: String) -> (size: UInt64, reclaimable: UInt64, count: Int)? {
            guard let s = o[key] as? [String: Any], let size = uint(s["TotalSize"]) else { return nil }
            return (size, uint(s["Reclaimable"]) ?? 0, int(s["TotalCount"]) ?? 0)
        }
        func sum(_ list: [[String: Any]], _ size: ([String: Any]) -> UInt64?, unused: ([String: Any]) -> Bool) -> (UInt64, UInt64) {
            list.reduce((UInt64(0), UInt64(0))) { acc, item in
                let value = size(item) ?? 0
                return (acc.0 + value, acc.1 + (unused(item) ? value : 0))
            }
        }
        let volumeSize = { (v: [String: Any]) in uint((v["UsageData"] as? [String: Any])?["Size"]) }
        let volumeRefs = { (v: [String: Any]) in int((v["UsageData"] as? [String: Any])?["RefCount"]) ?? 0 }

        let imageUse = summary("ImageUsage") ?? {
            let (_, unused) = sum(images, { uint($0["Size"]) }, unused: { (int($0["Containers"]) ?? 0) == 0 })
            return (uint(o["LayersSize"]) ?? sum(images, { uint($0["Size"]) }, unused: { _ in false }).0, unused, images.count)
        }()
        let containerUse = summary("ContainerUsage") ?? {
            let (size, unused) = sum(containers, { uint($0["SizeRw"]) }, unused: { ($0["State"] as? String) != "running" })
            return (size, unused, containers.count)
        }()
        let volumeUse = summary("VolumeUsage") ?? {
            let (size, unused) = sum(volumes, volumeSize, unused: { volumeRefs($0) == 0 })
            return (size, unused, volumes.count)
        }()
        let cacheUse = summary("BuildCacheUsage") ?? {
            let (size, unused) = sum(cache, { uint($0["Size"]) }, unused: { ($0["InUse"] as? Bool) != true })
            return (size, unused, cache.count)
        }()

        let storage = DockerStorage(
            images: imageUse.size, containers: containerUse.size, volumes: volumeUse.size, buildCache: cacheUse.size,
            reclaimable: imageUse.reclaimable + containerUse.reclaimable + volumeUse.reclaimable + cacheUse.reclaimable)
        return DockerDiskUsage(storage: storage, volumes: volumeUse.count)
    }

    /// Junta as leituras. `containers` já vem com o uso aplicado nos que estão rodando.
    public static func metrics(info: DockerInfo, containers: [DockerContainer], disk: DockerDiskUsage?) -> DockerMetrics {
        let running = containers.filter { $0.state == "running" }
        return DockerMetrics(
            available: true, version: info.version, engine: info.engine,
            total: info.total, running: info.running, paused: info.paused, stopped: info.stopped,
            unhealthy: containers.filter { $0.health == "unhealthy" }.count,
            images: info.images, volumes: disk?.volumes, cpus: info.cpus, memoryTotal: info.memoryTotal,
            cpu: running.reduce(0) { $0 + ($1.cpu ?? 0) },
            memory: running.reduce(0) { $0 + ($1.memory ?? 0) },
            storage: disk?.storage, containers: containers)
    }
}
