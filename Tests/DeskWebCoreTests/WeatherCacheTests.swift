import XCTest
@testable import DeskWebCore

final class WeatherCacheTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var folder: URL!
    private var file: URL { folder.appendingPathComponent("sub/weather.json") }

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func reading(age: TimeInterval = 0) -> CachedWeather {
        let snapshot = WeatherSnapshot(temperature: 21, code: 3, windSpeed: 5, windGusts: 9, isDay: true, updatedAt: "x",
                                       hourly: [WeatherHour(time: "2026-12-22T19:00", temperature: 20)])
        return CachedWeather(snapshot: snapshot, latitude: -10, longitude: -50, savedAt: now.addingTimeInterval(-age))
    }

    func testSavesAndLoads() throws {
        let cache = WeatherCache(file: file)
        XCTAssertNil(cache.load(latitude: -10, longitude: -50, now: now))
        try cache.save(reading())
        XCTAssertEqual(cache.load(latitude: -10, longitude: -50, now: now), reading())
    }

    func testCorruptFileIsIgnored() throws {
        let cache = WeatherCache(file: file)
        try cache.save(reading())
        try Data("{".utf8).write(to: file)
        XCTAssertNil(cache.load(latitude: -10, longitude: -50, now: now))
    }

    func testExpiresAfterStaleLimit() {
        XCTAssertTrue(reading(age: OpenMeteo.staleAfter).isUsable(latitude: -10, longitude: -50, now: now))
        XCTAssertFalse(reading(age: OpenMeteo.staleAfter + 1).isUsable(latitude: -10, longitude: -50, now: now))
        XCTAssertFalse(reading(age: -60).isUsable(latitude: -10, longitude: -50, now: now))
    }

    func testOnlyServesTheSamePlace() {
        XCTAssertTrue(reading().isUsable(latitude: -10.005, longitude: -50.005, now: now))
        XCTAssertFalse(reading().isUsable(latitude: -10.1, longitude: -50, now: now))
        XCTAssertFalse(reading().isUsable(latitude: -10, longitude: -50.1, now: now))
    }

    func testStatusValidation() {
        XCTAssertNoThrow(try OpenMeteo.validate(statusCode: 200))
        XCTAssertThrowsError(try OpenMeteo.validate(statusCode: 429)) { XCTAssertEqual($0 as? WeatherError, .rateLimited) }
        XCTAssertThrowsError(try OpenMeteo.validate(statusCode: 500)) { XCTAssertEqual($0 as? WeatherError, .unavailable) }
    }
}
