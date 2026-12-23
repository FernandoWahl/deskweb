import AppKit
import AudioToolbox
import CoreAudio
import CoreWLAN
import DeskWebCore
import Darwin
import IOKit
import IOKit.ps
import Network

/// Lê as métricas do macOS só com APIs públicas e sem permissões. Guarda as leituras anteriores
/// para calcular taxas (rede, disco) e uso de CPU. `readMain` roda na thread principal e `collect`, sempre numa
/// mesma fila fora dela.
final class SystemCollector {
    private var cpuTicks: [CPUTicks] = []
    private var download = RateMeter(), upload = RateMeter()
    private var diskRead = RateMeter(), diskWrite = RateMeter()
    private let pathMonitor = NWPathMonitor()
    /// Espaço dos volumes: a parte mais lenta da leitura, e muda pouco.
    private static let spaceInterval: TimeInterval = 30
    private var space: (root: VolumeMetrics?, volumes: [VolumeMetrics], at: TimeInterval)?
    private lazy var staticInfo = StaticInfo.read()
    /// Fora da thread principal; aqui só entra a última leitura.
    let docker = DockerCollector()

    init() {
        pathMonitor.start(queue: DispatchQueue(label: "deskweb.network"))
    }

    deinit {
        pathMonitor.cancel()
    }

    /// O que só a thread principal pode ler.
    struct MainReading {
        var dark = false
        var frontApp: String?, frontAppId: String?
        var docker: DockerMetrics?
    }

    func readMain(_ groups: Set<MetricGroup>) -> MainReading {
        var reading = MainReading()
        if groups.contains(.system) { reading.dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
        if groups.contains(.activity) {
            let front = frontApp()
            reading.frontApp = front?.localizedName
            reading.frontAppId = front?.bundleIdentifier
        }
        if groups.contains(.docker) { reading.docker = docker.latest() }
        return reading
    }

    func collect(_ groups: Set<MetricGroup>, main: MainReading) -> SystemSnapshot {
        var snapshot = SystemSnapshot()
        let now = ProcessInfo.processInfo.systemUptime
        if groups.contains(.cpu) { snapshot.cpu = cpu() }
        if groups.contains(.memory) { snapshot.memory = memory() }
        if groups.contains(.network) { snapshot.network = network(now: now) }
        if groups.contains(.disk) { snapshot.disk = disk(now: now) }
        if groups.contains(.power) { snapshot.power = power() }
        if groups.contains(.gpu) { snapshot.gpu = GPUMetrics(usage: gpuUsage()) }
        if groups.contains(.system) { snapshot.system = systemInfo(dark: main.dark) }
        if groups.contains(.activity) { snapshot.activity = activity(main) }
        if groups.contains(.docker) { snapshot.docker = main.docker }
        snapshot.updatedAt = ISO8601DateFormatter().string(from: Date())
        return snapshot
    }

    // MARK: - CPU

    private func cpu() -> CPUMetrics {
        let ticks = Self.readCPUTicks()
        var perCore: [Double] = []
        var user = 0.0, system = 0.0, total = 0.0
        if ticks.count == cpuTicks.count {
            for (old, new) in zip(cpuTicks, ticks) {
                let u = CPUTicks.usage(from: old, to: new)
                perCore.append((u.total * 10).rounded() / 10)
                total += u.total; user += u.user; system += u.system
            }
            let n = Double(max(ticks.count, 1))
            total /= n; user /= n; system /= n
        }
        cpuTicks = ticks

        var load = [Double](repeating: 0, count: 3)
        if getloadavg(&load, 3) != 3 { load = [] }

        return CPUMetrics(
            usage: (total * 10).rounded() / 10, user: (user * 10).rounded() / 10, system: (system * 10).rounded() / 10,
            cores: perCore, load: load.map { ($0 * 100).rounded() / 100 },
            count: ProcessInfo.processInfo.activeProcessorCount,
            performanceCores: Sysctl.int("hw.perflevel0.physicalcpu"),
            efficiencyCores: Sysctl.int("hw.perflevel1.physicalcpu"),
            thermal: Self.thermalName(ProcessInfo.processInfo.thermalState)
        )
    }

    private static func readCPUTicks() -> [CPUTicks] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(count)).map { core in
            let base = Int(CPU_STATE_MAX) * core
            func tick(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[base + Int(state)]) }
            return CPUTicks(user: tick(CPU_STATE_USER), system: tick(CPU_STATE_SYSTEM),
                            idle: tick(CPU_STATE_IDLE), nice: tick(CPU_STATE_NICE))
        }
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    // MARK: - Memória

    private func memory() -> MemoryMetrics? {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &size)
            }
        }
        guard result == KERN_SUCCESS else {
            NSLog("DeskWeb: host_statistics64 falhou (\(result))")
            return nil
        }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count &- stats.purgeable_count) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) != 0 { swap = xsw_usage() }

        let pressure: String
        switch Sysctl.int("kern.memorystatus_vm_pressure_level") {
        case 2: pressure = "warning"
        case 4: pressure = "critical"
        default: pressure = "normal"
        }

        return MemoryMetrics(
            total: ProcessInfo.processInfo.physicalMemory, used: app + wired + compressed,
            app: app, wired: wired, compressed: compressed, free: UInt64(stats.free_count) * page,
            pressure: pressure, swapTotal: swap.xsu_total, swapUsed: swap.xsu_used
        )
    }

    // MARK: - Rede

    private func network(now: TimeInterval) -> NetworkMetrics {
        let path = pathMonitor.currentPath
        let counters = Self.interfaceCounters()
        let interfaces = Self.ipv4Interfaces()
        let primary = path.availableInterfaces.first?.name

        return NetworkMetrics(
            online: path.status == .satisfied,
            type: Self.connectionType(path),
            expensive: path.isExpensive,
            constrained: path.isConstrained,
            vpn: interfaces.keys.contains { $0.hasPrefix("utun") || $0.hasPrefix("ipsec") || $0.hasPrefix("ppp") },
            localIP: primary.flatMap { interfaces[$0] } ?? interfaces.first { $0.key.hasPrefix("en") }?.value,
            download: download.rate(value: counters.received, time: now).rounded(),
            upload: upload.rate(value: counters.sent, time: now).rounded(),
            totalDownload: counters.received, totalUpload: counters.sent,
            wifi: Self.wifi()
        )
    }

    private static func connectionType(_ path: NWPath) -> String {
        guard path.status == .satisfied else { return "none" }
        if path.usesInterfaceType(.wifi) { return "wifi" }
        if path.usesInterfaceType(.wiredEthernet) { return "ethernet" }
        if path.usesInterfaceType(.cellular) { return "cellular" }
        return "other"
    }

    /// Bytes recebidos/enviados (64 bits) somando as interfaces físicas `en*`, sem contar VPN duas vezes.
    private static func interfaceCounters() -> (received: UInt64, sent: UInt64) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return (0, 0) }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0 else { return (0, 0) }

        var received: UInt64 = 0, sent: UInt64 = 0
        var offset = 0
        buffer.withUnsafeBytes { raw in
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.load(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2 {
                    let msg = raw.load(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(msg.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                        received &+= msg.ifm_data.ifi_ibytes
                        sent &+= msg.ifm_data.ifi_obytes
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return (received, sent)
    }

    /// Interfaces ativas com IPv4: nome -> endereço.
    private static func ipv4Interfaces() -> [String: String] {
        var result: [String: String] = [:]
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return result }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let addr = entry.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  entry.ifa_flags & UInt32(IFF_UP) != 0, entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                result[String(cString: entry.ifa_name)] = String(cString: host)
            }
        }
        return result
    }

    /// Sinal, ruído e velocidade (não precisam de Localização; o nome da rede precisa e fica para a fase 2).
    private static func wifi() -> WiFiMetrics? {
        guard let interface = CWWiFiClient.shared().interface(), interface.powerOn() else { return nil }
        let rssi = interface.rssiValue()
        guard rssi != 0 else { return nil }
        return WiFiMetrics(rssi: rssi, noise: interface.noiseMeasurement(), txRate: interface.transmitRate())
    }

    // MARK: - Disco

    private func disk(now: TimeInterval) -> DiskMetrics {
        let (root, volumes) = volumeSpace(now: now)
        let io = Self.diskIO()
        return DiskMetrics(
            total: root?.total ?? 0, free: root?.free ?? 0, used: (root?.total ?? 0) &- (root?.free ?? 0),
            read: diskRead.rate(value: io.read, time: now).rounded(),
            write: diskWrite.rate(value: io.write, time: now).rounded(),
            volumes: volumes
        )
    }

    private func volumeSpace(now: TimeInterval) -> (root: VolumeMetrics?, volumes: [VolumeMetrics]) {
        if let space, now - space.at < Self.spaceInterval { return (space.root, space.volumes) }
        let root = Self.volume(URL(fileURLWithPath: "/"))
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsLocalKey, .volumeIsBrowsableKey,
                                      .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                      .volumeAvailableCapacityKey]
        let volumes = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [])
            .compactMap { url -> VolumeMetrics? in
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.volumeIsLocal == true, values.volumeIsBrowsable == true else { return nil }
                return Self.volume(url)
            }
        space = (root, volumes, now)
        return (root, volumes)
    }

    private static func volume(_ url: URL) -> VolumeMetrics? {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys), let total = values.volumeTotalCapacity else { return nil }
        let free = values.volumeAvailableCapacityForImportantUsage.map { UInt64(max($0, 0)) }
            ?? UInt64(max(values.volumeAvailableCapacity ?? 0, 0))
        return VolumeMetrics(name: values.volumeName ?? url.lastPathComponent, path: url.path, total: UInt64(total), free: free)
    }

    /// Bytes lidos/escritos acumulados em todos os discos (IOBlockStorageDriver).
    private static func diskIO() -> (read: UInt64, write: UInt64) {
        var read: UInt64 = 0, write: UInt64 = 0
        for statistics in IORegistry.properties(matching: "IOBlockStorageDriver").compactMap({ $0["Statistics"] as? [String: Any] }) {
            read &+= (statistics["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            write &+= (statistics["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return (read, write)
    }

    // MARK: - Energia

    private func power() -> PowerMetrics {
        PowerSource.read()
    }

    // MARK: - GPU

    private func gpuUsage() -> Double? {
        IORegistry.properties(matching: "IOAccelerator")
            .compactMap { ($0["PerformanceStatistics"] as? [String: Any])?["Device Utilization %"] as? NSNumber }
            .map(\.doubleValue)
            .max()
    }

    // MARK: - Sistema

    private func systemInfo(dark: Bool) -> SystemInfoMetrics {
        let boot = Sysctl.bootTime() ?? Date().addingTimeInterval(-ProcessInfo.processInfo.systemUptime)
        return SystemInfoMetrics(
            hostname: staticInfo.hostname, osVersion: staticInfo.osVersion, model: staticInfo.model, chip: staticInfo.chip,
            uptime: Int(Date().timeIntervalSince(boot)), bootTime: ISO8601DateFormatter().string(from: boot),
            appearance: dark ? "dark" : "light"
        )
    }

    private struct StaticInfo {
        let hostname: String, osVersion: String, model: String, chip: String

        static func read() -> StaticInfo {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return StaticInfo(
                hostname: Host.current().localizedName ?? ProcessInfo.processInfo.hostName,
                osVersion: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)",
                model: Sysctl.string("hw.model") ?? "",
                chip: Sysctl.string("machdep.cpu.brand_string") ?? ""
            )
        }
    }

    // MARK: - Uso

    /// Último app em foco que não é o DeskWeb: no modo interação o DeskWeb fica na frente, e o widget
    /// continua mostrando (e reabrindo) o app em que você estava.
    private var lastFront: NSRunningApplication?

    private func frontApp() -> NSRunningApplication? {
        var front = NSWorkspace.shared.frontmostApplication
        if let app = front, app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            front = lastFront?.isTerminated == false ? lastFront : nil
        } else {
            lastFront = front
        }
        return front
    }

    private func activity(_ main: MainReading) -> ActivityMetrics {
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        let audio = AudioOutput.read()
        return ActivityMetrics(frontApp: main.frontApp, frontAppId: main.frontAppId,
                               idle: Int(idle), volume: audio.volume, muted: audio.muted)
    }
}

// MARK: - Auxiliares

enum Sysctl {
    static func int(_ name: String) -> Int? {
        var value: Int64 = 0
        var size = MemoryLayout<Int64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        switch size {
        case 4: return Int(Int32(truncatingIfNeeded: value))
        default: return Int(value)
        }
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    static func bootTime() -> Date? {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0 else { return nil }
        return Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000)
    }
}

enum IORegistry {
    /// Propriedades de todos os serviços de uma classe do IOKit.
    static func properties(matching className: String) -> [[String: Any]] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [[String: Any]] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any] {
                result.append(dict)
            }
        }
        return result
    }
}

enum AudioOutput {
    /// Volume (0–100) e mudo da saída padrão; nil quando o dispositivo não expõe (ex.: HDMI).
    static func read() -> (volume: Int?, muted: Bool?) {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return (nil, nil) }

        var volume = Float32(0)
        size = UInt32(MemoryLayout<Float32>.size)
        address = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                             mScope: kAudioDevicePropertyScopeOutput,
                                             mElement: kAudioObjectPropertyElementMain)
        let hasVolume = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr

        var muted = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyMute
        let hasMute = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr

        return (hasVolume ? Int((volume * 100).rounded()) : nil, hasMute ? muted != 0 : nil)
    }
}
