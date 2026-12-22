@testable import DeskWebCore
import XCTest

final class ReleaseNotesTests: XCTestCase {
    func testParsesHeadingsBulletsAndParagraphs() {
        let body = """
        ## Novidades

        - Nuvens vetoriais
        * Vento em rajadas

        ## Correções
        - Papel de parede não remonta

        **Todas as mudanças**: https://github.com/x/y/compare/v1...v2
        """
        XCTAssertEqual(ReleaseNotes.parse(body), [
            .heading("Novidades"),
            .bullet("Nuvens vetoriais"),
            .bullet("Vento em rajadas"),
            .heading("Correções"),
            .bullet("Papel de parede não remonta"),
            .paragraph("**Todas as mudanças**: https://github.com/x/y/compare/v1...v2"),
        ])
        XCTAssertEqual(ReleaseNotes.parse("\n  \n#\n"), [])
    }

    func testReleaseURL() {
        XCTAssertEqual(ReleaseNotes.url(repository: "dono/repo", version: "0.24.0")?.absoluteString,
                       "https://api.github.com/repos/dono/repo/releases/tags/v0.24.0")
    }

    func testShowsOnlyAfterAnUpdate() {
        XCTAssertTrue(WhatsNewPolicy.shouldShow(lastSeen: "0.23.0", current: "0.24.0"))
        XCTAssertFalse(WhatsNewPolicy.shouldShow(lastSeen: "0.24.0", current: "0.24.0"))
        XCTAssertFalse(WhatsNewPolicy.shouldShow(lastSeen: "0.25.0", current: "0.24.0"))
        XCTAssertFalse(WhatsNewPolicy.shouldShow(lastSeen: nil, current: "0.24.0"), "primeira instalação")
        XCTAssertFalse(WhatsNewPolicy.shouldShow(lastSeen: "0.23.0", current: "dev"))
    }

    func testOnboardingShowsOnlyOnAFreshInstall() {
        XCTAssertTrue(OnboardingPolicy.shouldShow(done: false, started: false, lastSeenVersion: nil), "instalação nova")
        XCTAssertFalse(OnboardingPolicy.shouldShow(done: true, started: true, lastSeenVersion: nil), "já viu ou fechou")
        XCTAssertFalse(OnboardingPolicy.shouldShow(done: false, started: false, lastSeenVersion: "0.31.5"), "atualizou de uma versão antiga")
        XCTAssertTrue(OnboardingPolicy.shouldShow(done: false, started: true, lastSeenVersion: "0.31.5"), "o app saiu no meio da apresentação")
    }
}
