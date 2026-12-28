import XCTest
@testable import DeskWebCore

final class AccountsTests: XCTestCase {
    private let github = Account(id: "g", service: .github, name: "GitHub", url: "https://github.com/", key: "ghp_segredo")
    private let enterprise = Account(id: "e", service: .github, name: "GHE", url: "https://git.empresa.com", key: "t")
    private let gitlab = Account(id: "l", service: .gitlab, name: "GitLab", url: "https://gitlab.com", key: "glpat")
    private let kanban = Account(id: "k", service: .kanbanize, name: "Kanban", url: "https://empresa.kanbanize.com", key: "3f9a1234")
    private let proxy = Account(id: "p", service: .kanbanize, name: "Proxy", url: "https://n8n.exemplo.com/webhook/kanbanize", key: "")

    func testWebLinksCarryOnlyTheAddress() {
        let broken = Account(id: "x", service: .gitlab, name: "Quebrada", url: "ftp://nada", key: "k")
        let links = Account.webLinks([github, kanban, broken])
        XCTAssertEqual(links, ["g": "https://github.com", "k": "https://empresa.kanbanize.com"])
        XCTAssertFalse(links.values.contains { $0.contains("segredo") || $0.contains("3f9a") })
    }

    func testGitHubDotComGoesToApiHost() throws {
        XCTAssertEqual(try AccountRequest.url(for: github, path: "/user/repos?sort=pushed").absoluteString,
                       "https://api.github.com/user/repos?sort=pushed")
        XCTAssertEqual(try AccountRequest.url(for: github, path: "/graphql").absoluteString, "https://api.github.com/graphql")
    }

    func testGitHubEnterpriseUsesItsOwnApiPaths() throws {
        XCTAssertEqual(try AccountRequest.url(for: enterprise, path: "/user").absoluteString, "https://git.empresa.com/api/v3/user")
        XCTAssertEqual(try AccountRequest.url(for: enterprise, path: "/graphql").absoluteString, "https://git.empresa.com/api/graphql")
    }

    func testGitLabAndKanbanizeOnlyReachTheApi() throws {
        XCTAssertEqual(try AccountRequest.url(for: gitlab, path: "/api/graphql").absoluteString, "https://gitlab.com/api/graphql")
        XCTAssertEqual(try AccountRequest.url(for: proxy, path: "/api/v2/me").absoluteString,
                       "https://n8n.exemplo.com/webhook/kanbanize/api/v2/me")
        XCTAssertThrowsError(try AccountRequest.url(for: gitlab, path: "/users/sign_in"))
        XCTAssertThrowsError(try AccountRequest.url(for: kanban, path: "/"))
    }

    func testPathsCannotEscapeTheAccountHost() {
        let bad = ["api/v2/me", "//evil.com/api/v2", "/api/../../etc", "/api/%2e%2e/x", "/api/v2/@evil.com",
                   "/api/v2\\x", "/api/v2/x#frag", "/api/v2/ x", "https://evil.com/api/v2"]
        for path in bad {
            XCTAssertThrowsError(try AccountRequest.url(for: kanban, path: path), path)
        }
        // @me na busca do GitHub vai na query, que é permitida.
        XCTAssertNoThrow(try AccountRequest.url(for: github, path: "/search/issues?q=review-requested:@me"))
    }

    func testRequestCarriesTheKeyAndOnlyAllowedHeaders() throws {
        let request = try AccountRequest.make(account: kanban, path: "/api/v2/me",
                                              headers: ["apikey": "trocada", "Authorization": "x", "Content-Type": "application/json"])
        XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "3f9a1234")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertFalse(request.httpShouldHandleCookies)

        let gh = try AccountRequest.make(account: github, path: "/graphql", method: "post", body: "{}")
        XCTAssertEqual(gh.httpMethod, "POST")
        XCTAssertEqual(gh.value(forHTTPHeaderField: "Authorization"), "Bearer ghp_segredo")
        XCTAssertEqual(gh.httpBody, Data("{}".utf8))

        let semChave = try AccountRequest.make(account: proxy, path: "/api/v2/me")
        XCTAssertNil(semChave.value(forHTTPHeaderField: "apikey"))
    }

    func testMethodsBodyAndAddressAreChecked() {
        XCTAssertThrowsError(try AccountRequest.make(account: github, path: "/user", method: "DELETE")) {
            XCTAssertEqual($0 as? AccountError, .invalidMethod)
        }
        let big = String(repeating: "a", count: AccountRequest.maxBody + 1)
        XCTAssertThrowsError(try AccountRequest.make(account: github, path: "/graphql", method: "POST", body: big)) {
            XCTAssertEqual($0 as? AccountError, .bodyTooLarge)
        }
        let semEsquema = Account(service: .gitlab, name: "x", url: "gitlab.com", key: "")
        XCTAssertThrowsError(try AccountRequest.url(for: semEsquema, path: "/api/v4/user")) {
            XCTAssertEqual($0 as? AccountError, .invalidAddress)
        }
        XCTAssertNil(Account(service: .gitlab, name: "x", url: "ftp://gitlab.com", key: "").baseURL)
    }

    func testExposedHeadersAndIdentity() {
        let headers = AccountRequest.exposed(["X-RateLimit-Remaining": "0", "Set-Cookie": "s=1", "Content-Type": "application/json"])
        XCTAssertEqual(headers, ["x-ratelimit-remaining": "0", "content-type": "application/json"])
        XCTAssertEqual(AccountRequest.identity(from: Data(#"{"login":"ana"}"#.utf8)), "ana")
        XCTAssertEqual(AccountRequest.identity(from: Data(#"{"data":{"username":"bia"}}"#.utf8)), "bia")
        XCTAssertNil(AccountRequest.identity(from: Data("[]".utf8)))
        XCTAssertTrue(AccountRequest.lacksApiAccess(Data(#"{"error":{"code":"A000"}}"#.utf8)))
        XCTAssertFalse(AccountRequest.lacksApiAccess(Data(#"{"error":{"code":"A001"}}"#.utf8)))
        XCTAssertFalse(AccountRequest.lacksApiAccess(Data()))
    }

    func testMaskedKeyAndSuggestedName() {
        XCTAssertEqual(kanban.maskedKey, "••••1234")
        XCTAssertEqual(proxy.maskedKey, "")
        XCTAssertEqual(Account.suggestedName(service: .gitlab, url: "https://gitlab.com/"), "GitLab · gitlab.com")
        XCTAssertEqual(Account.suggestedName(service: .kanbanize, url: ""), "Kanbanize")
    }

    func testHealthServicesOnlyReachTheApi() throws {
        for (raw, base) in [("opengym", "http://192.168.0.10:8080"), ("opennutrition", "http://192.168.0.10:3000/")] {
            let service = try XCTUnwrap(AccountService(rawValue: raw))
            let account = Account(id: "s", service: service, name: "", url: base, key: "tok")
            let request = try AccountRequest.make(account: account, path: service.testPath, method: "GET", headers: [:], body: nil)
            XCTAssertEqual(request.url?.path, service.testPath.components(separatedBy: "?")[0])
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
            XCTAssertThrowsError(try AccountRequest.url(for: account, path: "/admin"))
        }
    }

    func testAnAccountFromANewerVersionDoesNotHideTheOthers() {
        let defaults = UserDefaults(suiteName: "AccountsTests-\(UUID().uuidString)")!
        defaults.set(Data(#"[{"id":"n","service":"futuro","name":"","url":"","key":""},{"id":"g","service":"github","name":"G","url":"https://github.com","key":"k"}]"#.utf8), forKey: "accounts")
        XCTAssertEqual(ScreenStore(defaults: defaults).accounts.map(\.id), ["g"])
    }

    func testStoreSavesRemovesAndCountsUsage() {
        let defaults = UserDefaults(suiteName: "AccountsTests-\(UUID().uuidString)")!
        let store = ScreenStore(defaults: defaults)
        store.saveAccount(kanban)
        store.saveAccount(github)
        var edited = kanban
        edited.name = "Kanban novo"
        store.saveAccount(edited)
        XCTAssertEqual(store.accounts.map(\.name), ["Kanban novo", "GitHub"])
        XCTAssertEqual(store.account(id: "k")?.key, "3f9a1234")

        var layer = store.widgets(for: "tela")
        layer.widgets = [
            WidgetPlacement(widget: "user:kanban-meus", x: 0, y: 0, w: 2, h: 2, options: ["conta": .string("k")]),
            WidgetPlacement(widget: "user:kanban-fluxo", x: 2, y: 0, w: 2, h: 2, options: ["conta": .string("k"), "board": .string("42")]),
            WidgetPlacement(widget: "user:github-prs", x: 4, y: 0, w: 2, h: 2),
        ]
        store.setWidgets(layer, for: "tela")
        XCTAssertEqual(store.accountUsage("k"), 2)
        XCTAssertEqual(store.accountUsage("g"), 0)

        store.removeAccount(id: "k")
        XCTAssertNil(store.account(id: "k"))
    }
}
