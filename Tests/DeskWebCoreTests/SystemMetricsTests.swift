import XCTest
@testable import DeskWebCore

final class SystemMetricsTests: XCTestCase {
    static func fullSnapshot() -> SystemSnapshot {
        var s = SystemSnapshot()
        s.cpu = CPUMetrics(usage: 23.456, user: 15, system: 8.456, cores: [40, 12.5], load: [2.1, 1.8, 1.6], count: 12,
                           performanceCores: 6, efficiencyCores: 6, thermal: "nominal")
        s.memory = MemoryMetrics(total: 16, used: 12, app: 8, wired: 2, compressed: 2, free: 1, pressure: "normal", swapTotal: 2, swapUsed: 1)
        s.network = NetworkMetrics(online: true, type: "wifi", expensive: false, constrained: false, vpn: false, localIP: "192.168.0.10",
                                   download: 1250000, upload: 84000.5, totalDownload: 9, totalUpload: 1,
                                   wifi: WiFiMetrics(rssi: -52, noise: -92, txRate: 866))
        s.disk = DiskMetrics(total: 100, free: 40, used: 60, read: 5, write: 1,
                             volumes: [VolumeMetrics(name: "Macintosh HD", path: "/", total: 100, free: 40)])
        s.power = PowerMetrics(hasBattery: true, percent: 76, charging: false, pluggedIn: true, timeRemaining: 214, lowPowerMode: false)
        s.gpu = GPUMetrics(usage: 18)
        s.system = SystemInfoMetrics(hostname: "Mac", osVersion: "26.7.3", model: "Mac15,7", chip: "Apple M3 Pro",
                                     uptime: 86400, bootTime: "2026-12-09T21:00:00Z", appearance: "dark")
        s.activity = ActivityMetrics(frontApp: "Code", frontAppId: "com.microsoft.VSCode", idle: 42, volume: 60, muted: false)
        s.docker = DockerMetrics(available: true, version: "29.1.3", engine: "Docker Desktop", total: 3, running: 2, paused: 0,
                                 stopped: 1, unhealthy: 1, images: 5, volumes: 4, cpus: 10, memoryTotal: 8_000_000_000,
                                 cpu: 37.5, memory: 1_000_000,
                                 storage: DockerStorage(images: 10, containers: 1, volumes: 2, buildCache: 3, reclaimable: 4),
                                 containers: [DockerContainer(id: "746f578e9cb5", name: "db", image: "postgres:18", state: "running", status: "Up 2 hours")])
        s.updatedAt = "2026-12-10T22:00:00Z"
        return s
    }

    private func query(_ s: SystemSnapshot) -> [String: String] {
        Dictionary(s.queryItems.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
    }

    func testFlattensGroupsWithPrefixAndSnakeCase() {
        let q = query(Self.fullSnapshot())
        XCTAssertEqual(q["deskweb_cpu_usage"], "23.46")
        XCTAssertEqual(q["deskweb_cpu_performance_cores"], "6")
        XCTAssertEqual(q["deskweb_cpu_cores"], "40,12.50")
        XCTAssertEqual(q["deskweb_cpu_load"], "2.10,1.80,1.60")
        XCTAssertEqual(q["deskweb_network_online"], "1")
        XCTAssertEqual(q["deskweb_network_local_ip"], "192.168.0.10")
        XCTAssertEqual(q["deskweb_network_wifi_rssi"], "-52")
        XCTAssertEqual(q["deskweb_network_upload"], "84000.50")
        XCTAssertEqual(q["deskweb_power_low_power_mode"], "0")
        XCTAssertEqual(q["deskweb_system_os_version"], "26.7.3")
        XCTAssertNil(q["deskweb_disk_volumes"])                     // lista de objetos: só no JS
        XCTAssertEqual(q["deskweb_docker_running"], "2")
        XCTAssertEqual(q["deskweb_docker_storage_build_cache"], "3")
        XCTAssertEqual(q["deskweb_docker_storage_total"], "16")
        XCTAssertNil(q["deskweb_docker_containers"])
        XCTAssertNil(q["deskweb_updated_at"])
    }

    func testDisabledGroupsAreOmitted() {
        var s = SystemSnapshot()
        s.gpu = GPUMetrics(usage: nil)
        XCTAssertTrue(s.queryItems.isEmpty)
        XCTAssertEqual(s.json(), "{\"gpu\":{}}")
    }

    /// O catálogo da tela Parâmetros tem que bater com o que a URL realmente leva.
    func testCatalogMatchesRealQueryNames() {
        let real = Set(Self.fullSnapshot().queryItems.map(\.name))
        let documented = Set(ParamCatalog.sections.filter { $0.group != nil }.flatMap(\.params).compactMap(\.urlName))
        XCTAssertEqual(real.subtracting(documented), [], "na URL sem documentação")
        XCTAssertEqual(documented.subtracting(real), [], "documentado mas ausente na URL")
    }

    func testCatalogCoversEveryGroup() {
        let groups = Set(ParamCatalog.sections.compactMap(\.group))
        XCTAssertEqual(groups, Set(MetricGroup.allCases))
    }

    func testCPUUsageHandlesCounterWrap() {
        let old = CPUTicks(user: UInt32.max - 9, system: 0, idle: 0, nice: 0)
        let new = CPUTicks(user: 10, system: 20, idle: 50, nice: 10) // user deu a volta: +20
        let u = CPUTicks.usage(from: old, to: new)
        XCTAssertEqual(u.total, 50, accuracy: 0.001)   // (20+10+20) / 100
        XCTAssertEqual(u.user, 30, accuracy: 0.001)
        XCTAssertEqual(u.system, 20, accuracy: 0.001)
        XCTAssertEqual(CPUTicks.usage(from: new, to: new).total, 0)
    }

    func testSnakeCase() {
        XCTAssertEqual(QueryFlattener.snakeCase("localIP"), "local_ip")
        XCTAssertEqual(QueryFlattener.snakeCase("ipAddress"), "ip_address")
        XCTAssertEqual(QueryFlattener.snakeCase("URLValue"), "url_value")
        XCTAssertEqual(QueryFlattener.snakeCase("swapUsed"), "swap_used")
        XCTAssertEqual(QueryFlattener.snakeCase("usage"), "usage")
    }

    func testRateMeter() {
        var meter = RateMeter()
        XCTAssertEqual(meter.rate(value: 1000, time: 10), 0)   // primeira leitura
        XCTAssertEqual(meter.rate(value: 3000, time: 12), 1000)
        XCTAssertEqual(meter.rate(value: 100, time: 13), 0)    // contador zerado
    }

    func testSystemSettingsDefaultsAndDecoding() throws {
        XCTAssertEqual(SystemSettings().groups, Set(MetricGroup.allCases))
        let s = try JSONDecoder().decode(SystemSettings.self, from: Data(#"{"groups":["cpu","inexistente"],"interval":7}"#.utf8))
        XCTAssertEqual(s.groups, [.cpu])
        XCTAssertEqual(s.interval, 2) // intervalo fora da lista volta ao padrão
        let back = try JSONDecoder().decode(SystemSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }
}
