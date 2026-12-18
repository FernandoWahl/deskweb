@testable import DeskWebCore
import XCTest

final class SatelliteTests: XCTestCase {
    private let sample = """
    ISS (ZARYA)
    1 25544U 98067A   26352.50000000  .00016717  00000-0  10270-3 0  9005
    2 25544  51.6416 247.4627 0006703 130.5360 325.0288 15.50377579 32411
    """

    func testParsesThreeLineTLE() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let tle = try Celestrak.parse(Data(sample.utf8), now: now)
        XCTAssertEqual(tle.name, "ISS (ZARYA)")
        XCTAssertTrue(tle.line1.hasPrefix("1 25544U"))
        XCTAssertTrue(tle.line2.hasPrefix("2 25544"))
        XCTAssertEqual(tle.fetched, now)
    }

    func testRejectsGarbage() {
        XCTAssertThrowsError(try Celestrak.parse(Data("No GP data found".utf8)))
        XCTAssertThrowsError(try Celestrak.parse(Data("1 short\n2 short".utf8)))
    }

    func testEncodesFetchedAsISODateInContext() throws {
        let tle = try Celestrak.parse(Data(sample.utf8), now: Date(timeIntervalSince1970: 0))
        let json = DeskContext(screen: .init(id: "1", name: "Tela", index: 0), space: nil, interactive: false, iss: tle).json()
        XCTAssertTrue(json.contains("\"iss\":{"))
        XCTAssertTrue(json.contains("\"fetched\":\"1970-01-01T00:00:00Z\""))
        let empty = DeskContext(screen: .init(id: "1", name: "Tela", index: 0), space: nil, interactive: false).json()
        XCTAssertTrue(empty.contains("\"iss\":null"))
    }
}
