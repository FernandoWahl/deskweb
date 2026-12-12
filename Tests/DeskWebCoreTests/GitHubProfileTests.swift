import XCTest
@testable import DeskWebCore

final class GitHubProfileTests: XCTestCase {
    func testAceitaUsuarioArrobaEEndereco() {
        XCTAssertEqual(GitHubProfile.username(from: "FernandoWahl"), "FernandoWahl")
        XCTAssertEqual(GitHubProfile.username(from: " @ana-souza "), "ana-souza")
        XCTAssertEqual(GitHubProfile.username(from: "https://github.com/ana/"), "ana")
        XCTAssertEqual(GitHubProfile.url(from: "ana")?.absoluteString, "https://github.com/ana")
    }

    func testRecusaOQueNaoEUsuario() {
        for texto in [nil, "", "a b", "-ana", "ana-", "a--b", "https://evil.com/ana", "ana/repo", String(repeating: "a", count: 40)] {
            XCTAssertNil(GitHubProfile.url(from: texto), texto ?? "nil")
        }
    }

    func testGaleriaLeGithubDoIndice() throws {
        let json = #"{"widgets":[{"id":"x","name":"X","description":"","category":"mac","version":"1.0","file":"x.widget.vue","icon":"cpu","size":[2,2],"network":false,"author":"Ana","github":"ana"}]}"#
        let entry = try XCTUnwrap(GalleryIndex.decode(Data(json.utf8)).widgets.first)
        XCTAssertEqual(entry.authorURL?.absoluteString, "https://github.com/ana")
    }
}
