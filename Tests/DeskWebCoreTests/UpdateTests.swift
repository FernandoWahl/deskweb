import XCTest
@testable import DeskWebCore

final class UpdateTests: XCTestCase {
    func testVersionParsingAndOrder() throws {
        XCTAssertEqual(AppVersion("v0.13.0")?.parts, [0, 13, 0])
        XCTAssertNil(AppVersion("latest"))
        XCTAssertNil(AppVersion(""))
        XCTAssertTrue(try XCTUnwrap(AppVersion("0.12.0")) < XCTUnwrap(AppVersion("0.12.1")))
        XCTAssertTrue(try XCTUnwrap(AppVersion("0.9.9")) < XCTUnwrap(AppVersion("0.10")))
        XCTAssertEqual(AppVersion("1.0"), AppVersion("1.0.0"))
        XCTAssertTrue(try XCTUnwrap(AppVersion("1.0.0-beta.2")) < XCTUnwrap(AppVersion("1.0.0")))
        XCTAssertTrue(try XCTUnwrap(AppVersion("1.0.0-beta.2")) < XCTUnwrap(AppVersion("1.0.0-beta.10")))
    }

    func testDecodesGitHubRelease() throws {
        let json = #"{"tag_name":"v0.13.0","name":"DeskWeb 0.13.0","html_url":"https://github.com/o/r/releases/tag/v0.13.0","body":"Novidades","draft":false,"prerelease":false,"published_at":"2026-12-20T10:00:00Z","assets":[]}"#
        let release = try GitHubRelease.decode(Data(json.utf8))
        XCTAssertEqual(release.version?.description, "0.13.0")
        XCTAssertEqual(release.htmlURL.absoluteString, "https://github.com/o/r/releases/tag/v0.13.0")
        XCTAssertTrue(UpdatePolicy.isNewer(release, than: "0.12.0"))
        XCTAssertFalse(UpdatePolicy.isNewer(release, than: "0.13.0"))
        XCTAssertFalse(UpdatePolicy.isNewer(release, than: "1.0"))
    }

    func testIgnoresDraftsAndPrereleases() throws {
        let json = #"{"tag_name":"v9.0.0","html_url":"https://x.y/z","draft":false,"prerelease":true}"#
        XCTAssertFalse(UpdatePolicy.isNewer(try GitHubRelease.decode(Data(json.utf8)), than: "0.12.0"))
    }

    func testCheckIsDueOncePerDay() {
        let now = Date()
        XCTAssertTrue(UpdatePolicy.isDue(lastCheck: nil, now: now))
        XCTAssertFalse(UpdatePolicy.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdatePolicy.isDue(lastCheck: now.addingTimeInterval(-90_000), now: now))
        XCTAssertTrue(UpdatePolicy.isDue(lastCheck: now.addingTimeInterval(3600), now: now)) // relógio voltou
    }
}
