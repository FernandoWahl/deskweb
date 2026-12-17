import XCTest
@testable import DeskWebCore

final class DockerTests: XCTestCase {
    private func data(_ text: String) -> Data { Data(text.utf8) }

    // MARK: HTTP

    func testBodyWithContentLength() throws {
        let raw = data("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n{}")
        XCTAssertEqual(try DockerHTTP.body(from: raw), data("{}"))
    }

    func testBodyDechunks() throws {
        let raw = data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n5\r\n{\"a\":\r\n3;x=1\r\n12}\r\n0\r\n\r\n")
        XCTAssertEqual(try DockerHTTP.body(from: raw), data("{\"a\":12}"))
    }

    func testBodyRejectsErrorStatusAndGarbage() {
        XCTAssertThrowsError(try DockerHTTP.body(from: data("HTTP/1.1 500 Internal Server Error\r\n\r\n"))) {
            XCTAssertEqual($0 as? DockerError, .status(500))
        }
        XCTAssertThrowsError(try DockerHTTP.body(from: data("sem cabeçalho")))
        XCTAssertThrowsError(try DockerHTTP.body(from: data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n")))
    }

    func testRequestKeepsConnectionCloseAndHTTP11() {
        let text = String(decoding: DockerHTTP.request(path: "/info"), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("GET /info HTTP/1.1\r\n"))
        XCTAssertTrue(text.contains("Connection: close\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\n"))
    }

    // MARK: Socket

    func testSocketCandidatesPutDockerHostFirstWithoutRepeats() {
        let paths = DockerSocket.candidates(home: "/Users/a", environment: ["DOCKER_HOST": "unix:///var/run/docker.sock"])
        XCTAssertEqual(paths.first, "/var/run/docker.sock")
        XCTAssertEqual(paths.filter { $0 == "/var/run/docker.sock" }.count, 1)
        XCTAssertTrue(paths.contains("/Users/a/.docker/run/docker.sock"))
        XCTAssertEqual(DockerSocket.candidates(home: "/h", environment: ["DOCKER_HOST": "tcp://1.2.3.4:2375"]).first,
                       "/h/.docker/run/docker.sock")
    }

    // MARK: Parser

    func testInfo() throws {
        let info = try DockerParser.info(data("""
        {"Containers":23,"ContainersRunning":15,"ContainersPaused":0,"ContainersStopped":8,"Images":60,
         "NCPU":10,"MemTotal":8319438848,"ServerVersion":"29.1.3","OperatingSystem":"Docker Desktop"}
        """))
        XCTAssertEqual(info.total, 23); XCTAssertEqual(info.running, 15); XCTAssertEqual(info.stopped, 8)
        XCTAssertEqual(info.images, 60); XCTAssertEqual(info.cpus, 10); XCTAssertEqual(info.memoryTotal, 8319438848)
        XCTAssertEqual(info.version, "29.1.3"); XCTAssertEqual(info.engine, "Docker Desktop")
        XCTAssertThrowsError(try DockerParser.info(data("[]")))
    }

    func testContainersSortHealthAndPorts() throws {
        let list = try DockerParser.containers(data("""
        [{"Id":"aaaaaaaaaaaaaaaa","Names":["/zeta"],"Image":"nginx","State":"exited","Status":"Exited (1) 2 hours ago","Created":10},
         {"Id":"bbbbbbbbbbbbbbbb","Names":["/web"],"Image":"app:1","State":"running","Status":"Up 3 minutes (unhealthy)","Created":20,
          "Labels":{"com.docker.compose.project":"loja"},
          "Ports":[{"IP":"0.0.0.0","PrivatePort":80,"PublicPort":8080,"Type":"tcp"},
                   {"IP":"::","PrivatePort":80,"PublicPort":8080,"Type":"tcp"},
                   {"PrivatePort":9000,"Type":"tcp"}]},
         {"Id":"cccccccccccccccc","Names":["/api"],"Image":"api","State":"running","Status":"Up 1 hour","Health":{"Status":"healthy"}}]
        """))
        XCTAssertEqual(list.map(\.name), ["api", "web", "zeta"])
        XCTAssertEqual(list[0].health, "healthy")
        XCTAssertEqual(list[1].health, "unhealthy")
        XCTAssertEqual(list[1].project, "loja")
        XCTAssertEqual(list[1].ports, ["8080:80/tcp"])
        XCTAssertEqual(list[1].id, "bbbbbbbbbbbb")
        XCTAssertNil(list[2].health)
    }

    func testHealthFromStatusText() {
        XCTAssertEqual(DockerParser.health(object: nil, status: "Up 5 seconds (health: starting)"), "starting")
        XCTAssertEqual(DockerParser.health(object: "none", status: "Up 1 hour (healthy)"), "healthy")
        XCTAssertNil(DockerParser.health(object: "", status: "Up 1 hour"))
    }

    func testStatsMemoryWithoutCacheNetworkAndBlock() throws {
        let stats = try DockerParser.stats(data("""
        {"cpu_stats":{"cpu_usage":{"total_usage":2000},"system_cpu_usage":20000,"online_cpus":4},
         "precpu_stats":{"cpu_usage":{"total_usage":0},"system_cpu_usage":0},
         "memory_stats":{"usage":1000,"limit":8000,"stats":{"inactive_file":300}},
         "networks":{"eth0":{"rx_bytes":10,"tx_bytes":1},"eth1":{"rx_bytes":5,"tx_bytes":2}},
         "blkio_stats":{"io_service_bytes_recursive":[{"op":"read","value":7},{"op":"Write","value":3},{"op":"read","value":1}]},
         "pids_stats":{"current":9}}
        """))
        XCTAssertEqual(stats.cpu, DockerCPUSample(total: 2000, system: 20000, online: 4))
        XCTAssertNil(stats.previousCPU)                 // system_cpu_usage 0 = sem leitura anterior
        XCTAssertEqual(stats.memory, 700)
        XCTAssertEqual(stats.memoryLimit, 8000)
        XCTAssertEqual(stats.networkRx, 15); XCTAssertEqual(stats.networkTx, 3)
        XCTAssertEqual(stats.blockRead, 8); XCTAssertEqual(stats.blockWrite, 3)
        XCTAssertEqual(stats.pids, 9)
    }

    func testCPUUsageLikeDockerStats() {
        let old = DockerCPUSample(total: 1_000, system: 100_000, online: 10)
        let new = DockerCPUSample(total: 6_000, system: 200_000, online: 10)
        XCTAssertEqual(DockerCPUSample.usage(from: old, to: new) ?? -1, 50, accuracy: 0.001)
        XCTAssertNil(DockerCPUSample.usage(from: new, to: old))            // contador voltou (container reiniciado)
        XCTAssertNil(DockerCPUSample.usage(from: new, to: new))            // sem intervalo
    }

    func testDiskUsageFromSummaries() throws {
        let disk = try DockerParser.diskUsage(data("""
        {"ImageUsage":{"TotalSize":100,"Reclaimable":40,"TotalCount":6},
         "ContainerUsage":{"TotalSize":10,"Reclaimable":1,"TotalCount":3},
         "VolumeUsage":{"TotalSize":20,"Reclaimable":5,"TotalCount":4},
         "BuildCacheUsage":{"TotalSize":30,"Reclaimable":30,"TotalCount":9}}
        """))
        XCTAssertEqual(disk.storage, DockerStorage(images: 100, containers: 10, volumes: 20, buildCache: 30, reclaimable: 76))
        XCTAssertEqual(disk.storage.total, 160)
        XCTAssertEqual(disk.volumes, 4)
    }

    func testDiskUsageFromListsOnOlderAPIs() throws {
        let disk = try DockerParser.diskUsage(data("""
        {"LayersSize":100,
         "Images":[{"Size":60,"Containers":1},{"Size":40,"Containers":0}],
         "Containers":[{"SizeRw":4,"State":"running"},{"SizeRw":6,"State":"exited"}],
         "Volumes":[{"UsageData":{"Size":20,"RefCount":1}},{"UsageData":{"Size":5,"RefCount":0}},{"UsageData":{"Size":-1,"RefCount":-1}}],
         "BuildCache":[{"Size":30,"InUse":false},{"Size":7,"InUse":true}]}
        """))
        XCTAssertEqual(disk.storage.images, 100)
        XCTAssertEqual(disk.storage.containers, 10)
        XCTAssertEqual(disk.storage.volumes, 25)
        XCTAssertEqual(disk.storage.buildCache, 37)
        XCTAssertEqual(disk.storage.reclaimable, 40 + 6 + 5 + 30)
        XCTAssertEqual(disk.volumes, 3)
    }

    func testMetricsSumOnlyRunningContainers() {
        var running = DockerContainer(id: "a", name: "a", image: "i", state: "running", status: "Up", health: "unhealthy")
        running.apply(DockerStats(memory: 300), cpu: 12.5)
        var other = DockerContainer(id: "b", name: "b", image: "i", state: "running", status: "Up")
        other.apply(DockerStats(memory: 200), cpu: nil)
        let stopped = DockerContainer(id: "c", name: "c", image: "i", state: "exited", status: "Exited (0)")
        var info = DockerInfo(); info.total = 3; info.running = 2; info.stopped = 1; info.images = 4
        let m = DockerParser.metrics(info: info, containers: [running, other, stopped], disk: nil)
        XCTAssertTrue(m.available)
        XCTAssertEqual(m.cpu, 12.5)
        XCTAssertEqual(m.memory, 500)
        XCTAssertEqual(m.unhealthy, 1)
        XCTAssertNil(m.volumes); XCTAssertNil(m.storage)
        XCTAssertEqual(m.containers.count, 3)
    }

    func testUnavailableIsZeroedAndInURL() {
        var s = SystemSnapshot()
        s.docker = .unavailable
        let names = Dictionary(s.queryItems.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        XCTAssertEqual(names["deskweb_docker_available"], "0")
        XCTAssertEqual(names["deskweb_docker_running"], "0")
        XCTAssertNil(names["deskweb_docker_version"])
    }
}
