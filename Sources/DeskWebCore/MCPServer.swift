import Foundation

/// Erro de uma ação pedida pelo MCP; a mensagem volta para o agente.
public struct DeskActionError: Error, Equatable {
    public var message: String
    public init(_ message: String) { self.message = message }
}

/// Resultado de criar ou editar um widget pelo MCP.
public struct WidgetSaveResult: Equatable {
    public var id: String
    public var file: String
    /// Erro de compilação (com a linha), se houver. O arquivo fica gravado mesmo assim, para o agente corrigir.
    public var error: String?

    public init(id: String, file: String, error: String?) {
        self.id = id
        self.file = file
        self.error = error
    }
}

/// O que mudar num widget que já está na tela; o que faltar fica como está.
public struct WidgetChange: Equatable {
    public var options: [String: WidgetOptionValue]
    public var x: Int?, y: Int?, w: Int?, h: Int?

    /// `WidgetPlacement` com a posição e o tamanho pedidos.
    public func applied(to item: WidgetPlacement) -> WidgetPlacement {
        var item = item
        (item.x, item.y, item.w, item.h) = (x ?? item.x, y ?? item.y, w ?? item.w, h ?? item.h)
        return item
    }
}

/// O que o MCP pode fazer na mesa. O app implementa; os testes usam um falso.
public protocol DeskActions: AnyObject {
    var settings: AgentSettings { get }
    /// Telas, perfis, widgets na biblioteca e nas telas, sessões e cards.
    func desk() -> [String: Any]
    func postCard(_ input: InboxCardInput) -> InboxCard
    func removeCard(id: String) -> Bool
    var cards: [InboxCard] { get }
    func widgetGuide() -> String
    func readWidget(id: String) throws -> String
    func saveWidget(name: String, source: String, replacing: String?) throws -> WidgetSaveResult
    func addWidget(_ widget: String, screen: String?, options: [String: Any]?) throws -> [String: Any]
    func removeWidget(instance: String, screen: String?) throws
    func deleteWidget(id: String) throws
    func updateWidget(instance: String, screen: String?, change: WidgetChange) throws -> [String: Any]
    /// PNG da tela, ou só de um widget dela.
    @MainActor func takePhoto(screen: String?, instance: String?) async throws -> Data
    func setScreenURL(screen: String?, url: String?) throws -> [String: Any]
    func activateProfile(_ profile: String) throws -> [String: Any]
    /// Sem `folder`, na pasta do backup automático.
    @MainActor func createBackup(folder: String?) async throws -> [String: Any]
}

/// Servidor MCP (Streamable HTTP, respostas em JSON) em `POST /mcp`.
public final class MCPServer {
    public static let supportedVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]
    public weak var actions: DeskActions?
    private let appVersion: String

    public init(appVersion: String) {
        self.appVersion = appVersion
    }

    /// Uma mensagem JSON-RPC. nil = notificação (responder 202 sem corpo).
    @MainActor
    public func handle(_ body: Data) async -> Data? {
        guard let message = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        guard let method = message["method"] as? String else {
            return message["id"] == nil ? nil : failure(message["id"], -32600, "Invalid Request")
        }
        guard let id = message["id"], !(id is NSNull) else { return nil } // notificação (ex.: notifications/initialized)
        let params = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String ?? ""
            let version = Self.supportedVersions.contains(asked) ? asked : Self.supportedVersions[0]
            return success(id, [
                "protocolVersion": version,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "deskweb", "title": "DeskWeb", "version": appVersion],
                "instructions": Self.instructions,
            ])
        case "ping":
            return success(id, [:])
        case "tools/list":
            return success(id, ["tools": tools()])
        case "tools/call":
            guard let name = params["name"] as? String else { return failure(id, -32602, "Missing tool name") }
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            return success(id, await call(name, arguments))
        default:
            return failure(id, -32601, "Method not found: \(method)")
        }
    }

    static let instructions = """
    DeskWeb shows a web page as the macOS desktop wallpaper, with a grid of widgets on top. \
    Use get_desk first to see screens, profiles, widgets and cards. \
    To write a widget, read get_widget_guide, then save_widget; if it returns a compile error, fix the line and save again \
    with replace set to the same id. Widgets only appear on screens showing a built-in page (not a custom URL). \
    Cards (post_card) are short notices on the desktop: use an id to update the same card instead of creating many. \
    To ask the user something, post a card with buttons and read the answer with wait_for_answer. \
    After placing or changing a widget, look at it with take_screenshot.
    """

    // MARK: - Ferramentas

    private func tools() -> [[String: Any]] {
        let s = actions?.settings ?? AgentSettings()
        var list: [[String: Any]] = [
            tool("get_desk", "Screens (id, index, name, what each one shows, desks with their own profile), active profile, profiles, widgets in the library and on each screen, agent sessions and cards.",
                 [:], [], readOnly: true),
        ]
        if s.allowCards {
            list += [
                tool("post_card", "Show a card in the desktop inbox. The same id updates the card. Cards with ttl disappear after that many seconds.", [
                    "title": ["type": "string", "description": "Short title (up to 120 characters)."],
                    "text": ["type": "string", "description": "One or two lines of detail."],
                    "level": ["type": "string", "enum": ["info", "ok", "warning", "error"]],
                    "id": ["type": "string", "description": "Stable id to update this card later."],
                    "ttl": ["type": "number", "description": "Seconds until it disappears. Omit to keep it."],
                    "source": ["type": "string", "description": "Who sent it, e.g. the project name."],
                    "url": ["type": "string", "description": "Link opened when the card is clicked (https:, mailto:...)."],
                    "progress": ["type": "number", "description": "Progress bar, from 0 to 100. Update the same id as the work advances."],
                    "buttons": ["type": "array", "items": ["type": "string"], "maxItems": 4,
                                "description": "Up to 4 short answers the user can click (40 characters each). Read the click with wait_for_answer."],
                ], ["title"]),
                tool("wait_for_answer", "Wait for the user to click a button of a card. Returns the answer, or answered false when time is up: then call it again or go on without it.", [
                    "id": ["type": "string", "description": "Card id from post_card."],
                    "seconds": ["type": "number", "description": "How long to wait, from 0 to 50. Default: 50."],
                ], ["id"], readOnly: true),
                tool("remove_card", "Remove a card from the desktop inbox.", ["id": ["type": "string"]], ["id"], destructive: true),
            ]
        }
        if s.allowWidgets {
            list += [
                tool("get_widget_guide", "Full guide to writing a DeskWeb widget (.widget.vue): manifest, props, sizes, options, data available.",
                     [:], [], readOnly: true),
                tool("read_widget", "Source code of a widget in the library (id from get_desk).", ["id": ["type": "string"]], ["id"], readOnly: true),
                tool("save_widget", "Create a widget file in the library, or replace one (replace = its id). Returns compile errors with the line number.", [
                    "name": ["type": "string", "description": "File name for a new widget, e.g. 'Dollar and bitcoin'."],
                    "source": ["type": "string", "description": "Full .widget.vue source."],
                    "replace": ["type": "string", "description": "Id of an existing user widget to overwrite."],
                ], ["source"]),
                tool("add_widget_to_screen", "Place a library widget on a screen, in the first free spot.", [
                    "widget": ["type": "string", "description": "Widget id from get_desk (e.g. 'user:dolar' or 'clock')."],
                    "screen": ["type": "string", "description": "Screen id, index (1 = main) or name. Default: main screen."],
                    "options": ["type": "object", "description": "Option values by key, as in the widget manifest."],
                ], ["widget"]),
                tool("remove_widget_from_screen", "Remove a placed widget (instance id from get_desk) from a screen.", [
                    "instance": ["type": "string"],
                    "screen": ["type": "string", "description": "Screen id, index or name. Default: main screen."],
                ], ["instance"], destructive: true),
                tool("update_widget_on_screen", "Change the options, position or size of a placed widget (instance id from get_desk). What you omit stays as it is.", [
                    "instance": ["type": "string"],
                    "screen": ["type": "string", "description": "Screen id, index or name. Default: main screen."],
                    "options": ["type": "object", "description": "Option values to change, by key, as in the widget manifest."],
                    "x": ["type": "integer", "description": "Column of the left edge, from 0."],
                    "y": ["type": "integer", "description": "Row of the top edge, from 0."],
                    "w": ["type": "integer", "description": "Width in columns."],
                    "h": ["type": "integer", "description": "Height in rows."],
                ], ["instance"]),
                tool("delete_widget", "Move a widget file from the library to the trash and take it off every screen and profile. Only when the user asked for it.",
                     ["id": ["type": "string", "description": "Widget id from get_desk."]], ["id"], destructive: true),
                tool("take_screenshot", "Picture of what DeskWeb shows on a screen, or of one widget. It never includes the user's windows.", [
                    "screen": ["type": "string", "description": "Screen id, index or name. Default: main screen."],
                    "instance": ["type": "string", "description": "Only this widget (instance id from get_desk)."],
                ], [], readOnly: true),
            ]
        }
        if s.allowScreens {
            list += [
                tool("set_screen_url", "Show a web page on a screen, or go back to the built-in page with url empty.", [
                    "screen": ["type": "string", "description": "Screen id, index or name. Default: main screen."],
                    "url": ["type": "string", "description": "http(s) URL, localhost or a file path. Empty = built-in page."],
                ], []),
                tool("activate_profile", "Switch the active profile (page, widgets and URLs change together). Screens and desks with their own profile keep it.", [
                    "profile": ["type": "string", "description": "Profile id or name."],
                ], ["profile"]),
            ]
        }
        list.append(tool("create_backup", "Save a backup now. Without folder, it goes to the one chosen in DeskWeb › Settings › Backup › Automatic; if there is none, ask the user which folder to use and pass it. It never includes accounts, and old files are not deleted.", [
            "folder": ["type": "string", "description": "Existing folder, full path or starting with ~/. Used only for this backup. Pass it only if the user named it."],
        ], []))
        return list
    }

    private func tool(_ name: String, _ description: String, _ properties: [String: Any], _ required: [String],
                      readOnly: Bool = false, destructive: Bool = false) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return ["name": name, "description": description, "inputSchema": schema,
                "annotations": ["readOnlyHint": readOnly, "destructiveHint": destructive, "openWorldHint": false]]
    }

    @MainActor
    private func call(_ name: String, _ args: [String: Any]) async -> [String: Any] {
        guard let actions else { return result(error: "DeskWeb is not ready") }
        let s = actions.settings
        let needsCards = ["post_card", "remove_card", "wait_for_answer"], needsWidgets = ["get_widget_guide", "read_widget", "save_widget",
                                                                        "add_widget_to_screen", "remove_widget_from_screen", "update_widget_on_screen",
                                                                        "delete_widget", "take_screenshot"]
        let needsScreens = ["set_screen_url", "activate_profile"]
        if needsCards.contains(name) && !s.allowCards || needsWidgets.contains(name) && !s.allowWidgets
            || needsScreens.contains(name) && !s.allowScreens {
            return result(error: "This tool is turned off in DeskWeb › Settings › MCP.")
        }
        do {
            switch name {
            case "get_desk":
                return result(json: actions.desk())
            case "post_card":
                switch InboxCardInput.parse(args) {
                case .success(var input):
                    if input.source == nil { input.source = "MCP" }
                    let card = actions.postCard(input)
                    return result(json: ["id": card.id, "posted": true])
                case .failure(let error):
                    return result(error: "Invalid card: \(error)")
                }
            case "remove_card":
                let id = try string(args, "id")
                return actions.removeCard(id: id) ? result(json: ["removed": id]) : result(error: "No card with id \(id)")
            case "wait_for_answer":
                return try await waitForAnswer(try string(args, "id"), seconds: (args["seconds"] as? NSNumber)?.doubleValue ?? 50, actions)
            case "get_widget_guide":
                return result(text: actions.widgetGuide())
            case "read_widget":
                return result(text: try actions.readWidget(id: try string(args, "id")))
            case "save_widget":
                let source = try string(args, "source")
                let replacing = (args["replace"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                let name = (args["name"] as? String) ?? ""
                if replacing == nil && name.trimmingCharacters(in: .whitespaces).isEmpty { throw DeskActionError("Give a name for a new widget") }
                let saved = try actions.saveWidget(name: name, source: source, replacing: replacing)
                var out: [String: Any] = ["id": saved.id, "file": saved.file, "compiled": saved.error == nil]
                if let error = saved.error { out["error"] = error }
                return result(json: out, isError: saved.error != nil)
            case "add_widget_to_screen":
                return result(json: try actions.addWidget(try string(args, "widget"), screen: args["screen"].map { "\($0)" },
                                                          options: args["options"] as? [String: Any]))
            case "remove_widget_from_screen":
                try actions.removeWidget(instance: try string(args, "instance"), screen: args["screen"].map { "\($0)" })
                return result(json: ["removed": true])
            case "update_widget_on_screen":
                let change = WidgetChange(options: (args["options"] as? [String: Any] ?? [:]).compactMapValues(WidgetOptionValue.init(json:)),
                                          x: integer(args, "x"), y: integer(args, "y"), w: integer(args, "w"), h: integer(args, "h"))
                return result(json: try actions.updateWidget(instance: try string(args, "instance"), screen: args["screen"].map { "\($0)" }, change: change))
            case "delete_widget":
                let id = try string(args, "id")
                try actions.deleteWidget(id: id)
                return result(json: ["deleted": id])
            case "take_screenshot":
                let instance = (args["instance"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                let image = try await actions.takePhoto(screen: args["screen"].map { "\($0)" }, instance: instance)
                return ["content": [["type": "image", "data": image.base64EncodedString(), "mimeType": "image/png"]], "isError": false]
            case "set_screen_url":
                let url = (args["url"] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                return result(json: try actions.setScreenURL(screen: args["screen"].map { "\($0)" }, url: url))
            case "activate_profile":
                return result(json: try actions.activateProfile(try string(args, "profile")))
            case "create_backup":
                let folder = (args["folder"] as? String).map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
                return result(json: try await actions.createBackup(folder: folder))
            default:
                return result(error: "Unknown tool: \(name)")
            }
        } catch let error as DeskActionError {
            return result(error: error.message)
        } catch {
            return result(error: error.localizedDescription)
        }
    }

    /// Os clientes desistem de uma chamada perto de um minuto: quem quiser esperar mais chama de novo.
    @MainActor
    private func waitForAnswer(_ id: String, seconds: Double, _ actions: DeskActions) async throws -> [String: Any] {
        let end = Date().addingTimeInterval(min(50, max(0, seconds)))
        while true {
            guard let card = actions.cards.first(where: { $0.id == id }) else { throw DeskActionError("No card with id \(id): it expired or was removed") }
            if let answer = card.answer { return result(json: ["answered": true, "answer": answer]) }
            if card.buttons == nil { throw DeskActionError("This card has no buttons") }
            if Date() >= end { return result(json: ["answered": false]) }
            try await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    private func integer(_ args: [String: Any], _ key: String) -> Int? {
        (args[key] as? NSNumber).flatMap { Int(exactly: $0.doubleValue) }
    }

    private func string(_ args: [String: Any], _ key: String) throws -> String {
        guard let value = args[key] as? String, !value.isEmpty else { throw DeskActionError("Missing \(key)") }
        return value
    }

    private func result(text: String, isError: Bool = false) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    private func result(json: Any, isError: Bool = false) -> [String: Any] {
        let data = (try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return result(text: String(data: data, encoding: .utf8) ?? "{}", isError: isError)
    }

    private func result(error: String) -> [String: Any] {
        result(text: error, isError: true)
    }

    private func success(_ id: Any, _ result: [String: Any]) -> Data? {
        encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func failure(_ id: Any?, _ code: Int, _ message: String) -> Data? {
        encode(["jsonrpc": "2.0", "id": id ?? NSNull(), "error": ["code": code, "message": message]])
    }

    private func encode(_ object: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
    }
}
