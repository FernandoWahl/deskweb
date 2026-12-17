import DeskWebCore
import Darwin
import Foundation

/// Lê o Docker Engine pelo socket local, fora da thread principal. `latest()` devolve a última leitura e
/// pede outra quando ela ficou velha, sem esperar; `onChange` avisa quando o Docker liga, desliga ou dá a 1ª leitura.
/// Só leitura: nenhum endpoint que mude containers.
final class DockerCollector {
    /// Uso e lista de containers.
    static let refreshInterval: TimeInterval = 5
    /// `/system/df` percorre imagens e volumes: é pesado.
    static let diskInterval: TimeInterval = 300
    /// Containers com uso medido por leitura (cada um é uma chamada).
    static let statsLimit = 40

    var onChange: (() -> Void)?

    private let queue = DispatchQueue(label: "deskweb.docker", qos: .utility)
    private let lock = NSLock()
    private var cached: DockerMetrics?
    private var lastRefresh: TimeInterval = 0
    private var refreshing = false                                   // só na thread principal

    // Só na fila:
    private var socketPath: String?
    private var cpuSamples: [String: DockerCPUSample] = [:]
    private var disk: DockerDiskUsage?
    private var lastDisk: TimeInterval = 0

    func latest() -> DockerMetrics? {
        let now = ProcessInfo.processInfo.systemUptime
        if !refreshing, now - lastRefresh >= Self.refreshInterval {
            refreshing = true
            lastRefresh = now
            queue.async { [weak self] in self?.refresh() }
        }
        lock.lock(); defer { lock.unlock() }
        return cached
    }

    private func refresh() {
        let metrics = read()
        lock.lock()
        let previous = cached
        cached = metrics
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            refreshing = false
            if previous?.available != metrics.available { onChange?() }
        }
    }

    private func read() -> DockerMetrics {
        guard let path = socketPath ?? findSocket() else { return .unavailable }
        do {
            let info = try DockerParser.info(get("/info", socket: path))
            var containers = try DockerParser.containers(get("/containers/json?all=1", socket: path))
            measure(&containers, socket: path)
            refreshDisk(socket: path)
            return DockerParser.metrics(info: info, containers: containers, disk: disk)
        } catch {
            // Docker parado ou socket trocado (ex.: mudou do Docker Desktop para o OrbStack): procura de novo na próxima.
            socketPath = nil
            cpuSamples = [:]
            disk = nil
            lastDisk = 0
            return .unavailable
        }
    }

    /// CPU pela diferença entre esta leitura e a anterior do mesmo container (one-shot não traz a anterior).
    private func measure(_ containers: inout [DockerContainer], socket: String) {
        var samples: [String: DockerCPUSample] = [:]
        var measured = 0
        for index in containers.indices where containers[index].state == "running" && measured < Self.statsLimit {
            measured += 1
            let id = containers[index].id
            guard let stats = try? DockerParser.stats(get("/containers/\(id)/stats?stream=false&one-shot=true", socket: socket)) else { continue }
            var cpu: Double?
            if let current = stats.cpu {
                if let old = cpuSamples[id] ?? stats.previousCPU { cpu = DockerCPUSample.usage(from: old, to: current) }
                samples[id] = current
            }
            containers[index].apply(stats, cpu: cpu)
        }
        cpuSamples = samples
    }

    private func refreshDisk(socket: String) {
        let now = ProcessInfo.processInfo.systemUptime
        guard disk == nil || now - lastDisk >= Self.diskInterval else { return }
        lastDisk = now
        do {
            disk = try DockerParser.diskUsage(get("/system/df", socket: socket, timeout: 30))
        } catch {
            NSLog("DeskWeb: espaço do Docker indisponível: \(error)")   // mantém a leitura anterior
        }
    }

    private func findSocket() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for path in DockerSocket.candidates(home: home, environment: ProcessInfo.processInfo.environment) {
            guard Self.isSocket(path), (try? get("/_ping", socket: path)) != nil else { continue }
            socketPath = path
            return path
        }
        return nil
    }

    private static func isSocket(_ path: String) -> Bool {
        var info = stat()
        guard stat(path, &info) == 0 else { return false }      // segue links (/var/run/docker.sock)
        return (info.st_mode & S_IFMT) == S_IFSOCK
    }

    private func get(_ path: String, socket: String, timeout: Int = 5) throws -> Data {
        try DockerHTTP.body(from: UnixSocket.exchange(DockerHTTP.request(path: path), path: socket, timeout: timeout))
    }
}

/// Uma conversa HTTP por conexão num socket Unix: envia o pedido e lê até o outro lado fechar.
enum UnixSocket {
    enum Failure: Error { case path, socket(Int32), connect(Int32), write(Int32), read(Int32), tooLarge }

    static let maxResponse = 32 * 1024 * 1024

    static func exchange(_ request: Data, path: String, timeout: Int) throws -> Data {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Failure.socket(errno) }
        defer { close(fd) }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        var time = timeval(tv_sec: timeout, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count < capacity else { throw Failure.path }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { throw Failure.connect(errno) }

        try request.withUnsafeBytes { raw in
            var sent = 0
            while sent < raw.count {
                let n = write(fd, raw.baseAddress! + sent, raw.count - sent)
                guard n > 0 else { throw Failure.write(errno) }
                sent += n
            }
        }

        var response = Data()
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let n = read(fd, &chunk, chunk.count)
            if n == 0 { break }
            guard n > 0 else { throw Failure.read(errno) }
            response.append(chunk, count: n)
            guard response.count <= maxResponse else { throw Failure.tooLarge }
        }
        return response
    }
}
