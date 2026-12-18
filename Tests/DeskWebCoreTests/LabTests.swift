import XCTest
@testable import DeskWebCore

final class LabTests: XCTestCase {
    func testSourceRootPrefersOverrideAndExpandsTilde() {
        XCTAssertEqual(Lab.sourceRoot(override: "/a/b", bundled: "/c")?.path, "/a/b")
        XCTAssertEqual(Lab.sourceRoot(override: "  ", bundled: "/c")?.path, "/c")
        XCTAssertEqual(Lab.sourceRoot(override: "~/x", bundled: nil)?.path, (NSHomeDirectory() as NSString).appendingPathComponent("x"))
        XCTAssertNil(Lab.sourceRoot(override: nil, bundled: nil))
    }

    func testProblemChecksProjectAndDependencies() {
        let root = URL(fileURLWithPath: "/p")
        XCTAssertEqual(Lab.problem(root: nil), .noFolder)
        XCTAssertEqual(Lab.problem(root: root, exists: { _ in false }), .notProject)
        XCTAssertEqual(Lab.problem(root: root, exists: { $0 == "/p/web/lab.html" }), .noDependencies)
        XCTAssertNil(Lab.problem(root: root, exists: { _ in true }))
    }

    func testRetryDelayGrowsUpToAMinute() {
        XCTAssertEqual(Lab.retryDelay(failures: 0), 2)
        XCTAssertEqual(Lab.retryDelay(failures: 3), 8)
        XCTAssertEqual(Lab.retryDelay(failures: 10), 60)
    }

    func testTailKeepsLastLinesWithoutColors() {
        let out = "\u{1B}[32mVITE\u{1B}[0m ready\n\n  linha 2  \nError: Port 5173 is already in use\n"
        XCTAssertEqual(Lab.tail(out, lines: 2), "linha 2\nError: Port 5173 is already in use")
    }

    func testURLAndCommandUseTheSamePort() {
        XCTAssertEqual(Lab.url.absoluteString, "http://localhost:5173/lab.html")
        XCTAssertTrue(Lab.command.contains("--port 5173 --strictPort"))
    }
}

final class SecretTapsTests: XCTestCase {
    func testFourQuickTapsUnlock() {
        var taps = SecretTaps()
        let t0 = Date(timeIntervalSince1970: 0)
        XCTAssertFalse(taps.tap(at: t0))
        XCTAssertFalse(taps.tap(at: t0.addingTimeInterval(0.4)))
        XCTAssertFalse(taps.tap(at: t0.addingTimeInterval(0.8)))
        XCTAssertTrue(taps.tap(at: t0.addingTimeInterval(1.2)))
        XCTAssertEqual(taps.count, 0)
    }

    func testSlowTapStartsOver() {
        var taps = SecretTaps()
        let t0 = Date(timeIntervalSince1970: 0)
        for i in 0..<3 { _ = taps.tap(at: t0.addingTimeInterval(Double(i) * 0.3)) }
        XCTAssertFalse(taps.tap(at: t0.addingTimeInterval(10)))
        XCTAssertEqual(taps.count, 1)
    }
}
