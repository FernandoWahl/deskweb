import XCTest
@testable import DeskWebCore

final class NtfyTests: XCTestCase {
    private func account(url: String = "https://ntfy.sh", key: String = "", topics: String? = "alertas, backup",
                         minutes: Int? = nil) -> Account {
        Account(id: "n", service: .ntfy, name: "ntfy", url: url, key: key, topics: topics, cardMinutes: minutes)
    }

    // MARK: - Tópicos e campos

    func testTopicsFromFreeText() {
        XCTAssertEqual(NtfyMessage.topics(from: "alertas, backup\nci;ci  deploy_2"), ["alertas", "backup", "ci", "deploy_2"])
        XCTAssertEqual(NtfyMessage.topics(from: "ok, com espaço?, ../x, " + String(repeating: "a", count: 65)), ["ok", "com"])
        XCTAssertEqual(NtfyMessage.topics(from: nil), [])
        XCTAssertEqual(account(topics: "a").ntfyTopics, ["a"])
        XCTAssertEqual(Account(service: .github, name: "", url: "https://github.com", key: "", topics: "a").ntfyTopics, [])
    }

    func testPriorityNamesAndNumbers() {
        XCTAssertEqual(NtfyMessage.priority(from: "5"), 5)
        XCTAssertEqual(NtfyMessage.priority(from: "Urgent"), 5)
        XCTAssertEqual(NtfyMessage.priority(from: "low"), 2)
        XCTAssertNil(NtfyMessage.priority(from: "6"))
        XCTAssertNil(NtfyMessage.priority(from: "u=0"))
    }

    // MARK: - Card

    func testLevelFromTagsThenPriority() {
        XCTAssertEqual(NtfyMessage(topic: "t", tags: ["white_check_mark"]).level, .ok)
        XCTAssertEqual(NtfyMessage(topic: "t", tags: ["Warning", "backup"]).level, .warning)
        XCTAssertEqual(NtfyMessage(topic: "t", priority: 5, tags: ["tada"]).level, .ok) // a tag vence a prioridade
        XCTAssertEqual(NtfyMessage(topic: "t", tags: ["rotating_light"]).level, .error)
        XCTAssertEqual(NtfyMessage(topic: "t", priority: 5).level, .error)
        XCTAssertEqual(NtfyMessage(topic: "t", priority: 4).level, .warning)
        XCTAssertEqual(NtfyMessage(topic: "t", priority: 1).level, .info)
    }

    func testCardFromMessage() {
        let message = NtfyMessage(id: "sPs71M8A2T", topic: "backup", title: "Backup atrasado", message: "Último há 3 dias",
                                  priority: 4, click: "https://exemplo.com/backup")
        let input = message.cardInput(ttl: 3600)
        XCTAssertEqual(input, InboxCardInput(id: "ntfy-sPs71M8A2T", title: "Backup atrasado", text: "Último há 3 dias",
                                             level: .warning, source: "ntfy · backup", ttl: 3600, url: "https://exemplo.com/backup"))
    }

    func testCardWithoutTitleUsesTopicAndDropsUnsafeLinks() {
        let input = NtfyMessage(topic: "ci", message: "  Build verde  ", click: "javascript:alert(1)").cardInput(ttl: nil)
        XCTAssertEqual(input.title, "ci")
        XCTAssertEqual(input.text, "Build verde")
        XCTAssertNil(input.url)
        XCTAssertNil(input.ttl)
        XCTAssertNil(input.id)
    }

    func testCardRespectsCardLimits() {
        let input = NtfyMessage(topic: "t", title: String(repeating: "x", count: 300), message: String(repeating: "y", count: 900))
            .cardInput(ttl: nil)
        XCTAssertEqual(input.title.count, 120)
        XCTAssertEqual(input.text?.count, 500)
    }

    // MARK: - Assinatura

    func testStreamLineKeepsOnlyMessages() {
        let line = #"{"id":"abc","time":1700000000,"event":"message","topic":"alertas","title":"Disco","message":"92%","priority":5,"tags":["warning"],"click":"https://x.com"}"#
        XCTAssertEqual(NtfyMessage.streamLine(line),
                       NtfyMessage(id: "abc", topic: "alertas", title: "Disco", message: "92%", priority: 5, tags: ["warning"], click: "https://x.com"))
        XCTAssertNil(NtfyMessage.streamLine(#"{"id":"k","event":"keepalive","topic":"alertas"}"#))
        XCTAssertNil(NtfyMessage.streamLine(#"{"id":"o","event":"open","topic":"alertas"}"#))
        XCTAssertNil(NtfyMessage.streamLine("não é json"))
        XCTAssertEqual(NtfyMessage.streamLine(#"{"event":"message","topic":"a","priority":9}"#)?.priority, 3)
    }

    func testSubscribePathJoinsTopicsAndSince() {
        XCTAssertEqual(NtfyMessage.subscribePath(topics: ["a", "b"], since: nil), "/a,b/json")
        XCTAssertEqual(NtfyMessage.subscribePath(topics: ["a"], since: "sPs71M8A2T"), "/a/json?since=sPs71M8A2T")
        XCTAssertEqual(NtfyMessage.subscribePath(topics: ["a"], since: "1&x=1"), "/a/json") // since estranho fica de fora
        XCTAssertNil(NtfyMessage.subscribePath(topics: [], since: nil))
    }

    func testSubscribeRequestUsesAccountKey() throws {
        let token = try NtfyMessage.subscribeRequest(account: account(url: "http://localhost:8080/", key: "tk_abc"), since: "123")
        XCTAssertEqual(token.url?.absoluteString, "http://localhost:8080/alertas,backup/json?since=123")
        XCTAssertEqual(token.value(forHTTPHeaderField: "Authorization"), "Bearer tk_abc")
        XCTAssertEqual(token.timeoutInterval, 120)

        let basic = try NtfyMessage.subscribeRequest(account: account(key: "eu:senha"), since: nil)
        XCTAssertEqual(basic.value(forHTTPHeaderField: "Authorization"), "Basic " + Data("eu:senha".utf8).base64EncodedString())

        let anonymous = try NtfyMessage.subscribeRequest(account: account(), since: nil)
        XCTAssertNil(anonymous.value(forHTTPHeaderField: "Authorization"))

        XCTAssertThrowsError(try NtfyMessage.subscribeRequest(account: account(topics: ""), since: nil))
    }

    func testAccountDefaultsAndPaths() throws {
        XCTAssertEqual(account().cardTTL, 3600)
        XCTAssertNil(account(minutes: 0).cardTTL)
        XCTAssertEqual(account(minutes: 10).cardTTL, 600)
        XCTAssertEqual(AccountService.ntfy.defaultURL, "https://ntfy.sh")
        XCTAssertEqual(try AccountRequest.url(for: account(), path: "/alertas/json?poll=1").absoluteString, "https://ntfy.sh/alertas/json?poll=1")
        XCTAssertThrowsError(try AccountRequest.url(for: account(), path: "/../x"))
        XCTAssertNil(AccountRequest.identity(from: Data(#"{"username":"*","role":"anonymous"}"#.utf8)))
        XCTAssertEqual(AccountRequest.identity(from: Data(#"{"username":"fernando"}"#.utf8)), "fernando")
    }

    func testOldAccountsDecodeWithoutTopics() throws {
        let data = Data(#"[{"id":"g","service":"github","name":"GitHub","url":"https://github.com","key":"k"}]"#.utf8)
        let accounts = try JSONDecoder().decode([Account].self, from: data)
        XCTAssertNil(accounts.first?.topics)
        XCTAssertNil(accounts.first?.cardMinutes)
    }

    // MARK: - Publicação compatível

    func testPublishWithHeadersAndBody() {
        let result = NtfyMessage.publish(topic: "backup",
                                         headers: ["x-title": "Backup", "x-priority": "high", "x-tags": "warning,disco", "click": "https://x.com"],
                                         query: [:], body: Data("Último há 3 dias".utf8))
        XCTAssertEqual(try result.get(), NtfyMessage(topic: "backup", title: "Backup", message: "Último há 3 dias", priority: 4,
                                                     tags: ["warning", "disco"], click: "https://x.com"))
    }

    func testPublishWithQueryAndShortNames() {
        let result = NtfyMessage.publish(topic: "ci", headers: [:], query: ["t": "Deploy", "p": "5", "ta": "x", "m": "Falhou"], body: Data())
        XCTAssertEqual(try result.get(), NtfyMessage(topic: "ci", title: "Deploy", message: "Falhou", priority: 5, tags: ["x"]))
    }

    func testPublishEmptyIsTriggeredAndBadInputFails() {
        XCTAssertEqual(try NtfyMessage.publish(topic: "a", headers: [:], query: [:], body: Data()).get().message, "triggered")
        XCTAssertEqual(NtfyMessage.publish(topic: "a/b", headers: [:], query: [:], body: Data()), .failure(.badTopic))
        XCTAssertEqual(NtfyMessage.publish(topic: "a", headers: ["x-priority": "9"], query: [:], body: Data()), .failure(.badPriority("9")))
    }

    func testPublishJSON() {
        let body = Data(#"{"topic":"ci","title":"Deploy","message":"ok","priority":2,"tags":["tada"],"click":"https://x.com"}"#.utf8)
        XCTAssertEqual(try NtfyMessage.publish(topic: nil, headers: [:], query: [:], body: body).get(),
                       NtfyMessage(topic: "ci", title: "Deploy", message: "ok", priority: 2, tags: ["tada"], click: "https://x.com"))
        XCTAssertEqual(NtfyMessage.publish(topic: nil, headers: [:], query: [:], body: Data("x".utf8)), .failure(.notJSON))
        XCTAssertEqual(NtfyMessage.publish(topic: nil, headers: [:], query: [:], body: Data(#"{"message":"x"}"#.utf8)), .failure(.badTopic))
    }
}
