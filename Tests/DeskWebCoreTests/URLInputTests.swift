import XCTest
@testable import DeskWebCore

final class URLInputTests: XCTestCase {
    func testEmptyIsNil() {
        XCTAssertNil(URLInput.normalize("   "))
    }

    func testFullURLIsKept() {
        XCTAssertEqual(URLInput.normalize("https://lo.cafe/x?y=1")?.absoluteString, "https://lo.cafe/x?y=1")
        XCTAssertEqual(URLInput.normalize(" http://example.com ")?.absoluteString, "http://example.com")
    }

    func testDomainGetsHTTPS() {
        XCTAssertEqual(URLInput.normalize("example.com/page")?.absoluteString, "https://example.com/page")
    }

    func testLocalHostsGetHTTP() {
        XCTAssertEqual(URLInput.normalize("localhost:5173")?.absoluteString, "http://localhost:5173")
        XCTAssertEqual(URLInput.normalize("192.168.0.10:8080/a")?.absoluteString, "http://192.168.0.10:8080/a")
        XCTAssertEqual(URLInput.normalize("mac.local")?.absoluteString, "http://mac.local")
    }

    func testFilePaths() {
        XCTAssertEqual(URLInput.normalize("/tmp/a.html")?.path, "/tmp/a.html")
        XCTAssertTrue(URLInput.normalize("~/a.html")?.isFileURL ?? false)
        XCTAssertEqual(URLInput.normalize("file:///tmp/a.html")?.path, "/tmp/a.html")
    }

    func testFilePathKeepsQueryAndFragment() {
        let url = URLInput.normalize("/tmp/site/index.html?lat=-23.55&lon=-46.63&city=São Paulo#x")
        XCTAssertEqual(url?.isFileURL, true)
        XCTAssertEqual(url?.path, "/tmp/site/index.html")
        let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "lat" }?.value, "-23.55")
        XCTAssertEqual(items.first { $0.name == "city" }?.value, "São Paulo")
        XCTAssertEqual(url?.fragment, "x")
    }

    func testInvalidIsNil() {
        XCTAssertNil(URLInput.normalize("tem espaço no meio"))
    }
}
