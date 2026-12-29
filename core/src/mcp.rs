//! Servidor MCP em `POST /mcp`: agentes leem e mexem na mesa (MCPServer.swift). Os textos são os mesmos do Mac.

use crate::agents::AgentSettings;
use crate::inbox::CardInput;
use crate::local_api::{ActionResult, Desk, WidgetChange};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Map, Value, json};
use std::time::{Duration, Instant};

const VERSIONS: [&str; 3] = ["2025-06-18", "2025-03-26", "2024-11-05"];
const INSTRUCTIONS: &str = "DeskWeb shows a web page as the desktop wallpaper, with a grid of widgets on top. \
Use get_desk first to see screens, profiles, widgets and cards. \
To write a widget, read get_widget_guide, then save_widget; if it returns a compile error, fix the line and save again \
with replace set to the same id. Widgets only appear on screens showing a built-in page (not a custom URL). \
Cards (post_card) are short notices on the desktop: use an id to update the same card instead of creating many. \
To ask the user something, post a card with buttons and read the answer with wait_for_answer. \
After placing or changing a widget, look at it with take_screenshot.";

/// Responde uma mensagem JSON-RPC. Nada: era uma notificação.
pub fn answer(body: &[u8], desk: &dyn Desk, app_version: &str) -> Option<Value> {
    let Some(message) = serde_json::from_slice::<Value>(body).ok().filter(Value::is_object) else {
        return Some(failure(&Value::Null, -32700, "Parse error"));
    };
    let id = &message["id"];
    let Some(method) = message["method"].as_str() else {
        return message.get("id").map(|id| failure(id, -32600, "Invalid Request"));
    };
    if id.is_null() {
        return None;
    }
    let params = &message["params"];
    let result = match method {
        "initialize" => {
            let asked = params["protocolVersion"].as_str().unwrap_or_default();
            json!({
                "protocolVersion": VERSIONS.iter().find(|v| **v == asked).unwrap_or(&VERSIONS[0]),
                "capabilities": { "tools": { "listChanged": false } },
                "serverInfo": { "name": "deskweb", "title": "DeskWeb", "version": app_version },
                "instructions": INSTRUCTIONS,
            })
        }
        "ping" => json!({}),
        "tools/list" => json!({ "tools": tools(&desk.settings()) }),
        "tools/call" => {
            let Some(name) = params["name"].as_str() else { return Some(failure(id, -32602, "Missing tool name")) };
            let text = |text: String| json!({ "type": "text", "text": text });
            let (content, is_error) = match call(name, &params["arguments"], desk) {
                Ok(Reply::Text(reply)) => (text(reply), false),
                Ok(Reply::Image(png)) => (json!({ "type": "image", "data": STANDARD.encode(png), "mimeType": "image/png" }), false),
                Err(error) => (text(error), true),
            };
            json!({ "content": [content], "isError": is_error })
        }
        _ => return Some(failure(id, -32601, &format!("Method not found: {method}"))),
    };
    Some(json!({ "jsonrpc": "2.0", "id": id, "result": result }))
}

fn failure(id: &Value, code: i32, message: &str) -> Value {
    json!({ "jsonrpc": "2.0", "id": id, "error": { "code": code, "message": message } })
}

enum Reply {
    Text(String),
    Image(Vec<u8>),
}

#[derive(Clone, Copy, PartialEq)]
enum Hint {
    ReadOnly,
    Changes,
    Destructive,
}

fn tool(name: &str, description: &str, hint: Hint, required: &[&str], properties: Value) -> Value {
    json!({
        "name": name,
        "description": description,
        "inputSchema": { "type": "object", "properties": properties, "required": required },
        "annotations": {
            "readOnlyHint": hint == Hint::ReadOnly,
            "destructiveHint": hint == Hint::Destructive,
            "openWorldHint": false,
        },
    })
}

fn text(description: &str) -> Value {
    json!({ "type": "string", "description": description })
}

/// O ajuste que libera a ferramenta.
fn is_allowed(tool: &str, settings: &AgentSettings) -> bool {
    match tool {
        "post_card" | "remove_card" | "wait_for_answer" => settings.allow_cards,
        "get_widget_guide" | "read_widget" | "save_widget" | "add_widget_to_screen" | "remove_widget_from_screen"
        | "update_widget_on_screen" | "delete_widget" | "take_screenshot" => settings.allow_widgets,
        "set_screen_url" | "activate_profile" => settings.allow_screens,
        _ => true,
    }
}

fn tools(settings: &AgentSettings) -> Vec<Value> {
    use Hint::{Changes, Destructive, ReadOnly};
    let screen = text("Screen id, index (1 = main) or name. Default: main screen.");
    let all = [
        tool("get_desk", "Screens (id, index, name, what each one shows, desks with their own profile), active profile, profiles, widgets in the library and on each screen, agent sessions and cards.", ReadOnly, &[], json!({})),
        tool("post_card", "Show a card in the desktop inbox. The same id updates the card. Cards with ttl disappear after that many seconds.", Changes, &["title"], json!({
            "title": text("Short title (up to 120 characters)."),
            "text": text("One or two lines of detail."),
            "level": { "type": "string", "enum": ["info", "ok", "warning", "error"] },
            "id": text("Stable id to update this card later."),
            "ttl": { "type": "number", "description": "Seconds until it disappears. Omit to keep it." },
            "source": text("Who sent it, e.g. the project name."),
            "url": text("Link opened when the card is clicked (https:, mailto:...)."),
            "progress": { "type": "number", "description": "Progress bar, from 0 to 100. Update the same id as the work advances." },
            "buttons": {
                "type": "array", "items": { "type": "string" }, "maxItems": 4,
                "description": "Up to 4 short answers the user can click (40 characters each). Read the click with wait_for_answer.",
            },
        })),
        tool("wait_for_answer", "Wait for the user to click a button of a card. Returns the answer, or answered false when time is up: then call it again or go on without it.", ReadOnly, &["id"], json!({
            "id": text("Card id from post_card."),
            "seconds": { "type": "number", "description": "How long to wait, from 0 to 50. Default: 50." },
        })),
        tool("remove_card", "Remove a card from the desktop inbox.", Destructive, &["id"], json!({ "id": text("Card id.") })),
        tool("get_widget_guide", "Full guide to writing a DeskWeb widget (.widget.vue): manifest, props, sizes, options, data available.", ReadOnly, &[], json!({})),
        tool("read_widget", "Source code of a widget in the library (id from get_desk).", ReadOnly, &["id"], json!({ "id": text("Widget id.") })),
        tool("save_widget", "Create a widget file in the library, or replace one (replace = its id). Returns compile errors with the line number.", Changes, &["source"], json!({
            "name": text("File name for a new widget, e.g. 'Dollar and bitcoin'."),
            "source": text("Full .widget.vue source."),
            "replace": text("Id of an existing user widget to overwrite."),
        })),
        tool("add_widget_to_screen", "Place a library widget on a screen, in the first free spot.", Changes, &["widget"], json!({
            "widget": text("Widget id from get_desk (e.g. 'user:dolar')."),
            "screen": screen,
            "options": { "type": "object", "description": "Option values by key, as in the widget manifest." },
        })),
        tool("remove_widget_from_screen", "Remove a placed widget (instance id from get_desk) from a screen.", Destructive, &["instance"], json!({
            "instance": text("Instance id."),
            "screen": screen,
        })),
        tool("update_widget_on_screen", "Change the options, position or size of a placed widget (instance id from get_desk). What you omit stays as it is.", Changes, &["instance"], json!({
            "instance": text("Instance id."),
            "screen": screen,
            "options": { "type": "object", "description": "Option values to change, by key, as in the widget manifest." },
            "x": { "type": "integer", "description": "Column of the left edge, from 0." },
            "y": { "type": "integer", "description": "Row of the top edge, from 0." },
            "w": { "type": "integer", "description": "Width in columns." },
            "h": { "type": "integer", "description": "Height in rows." },
        })),
        tool("delete_widget", "Move a widget file from the library to the trash and take it off every screen and profile. Only when the user asked for it.", Destructive, &["id"], json!({
            "id": text("Widget id from get_desk."),
        })),
        tool("take_screenshot", "Picture of what DeskWeb shows on a screen, or of one widget. It never includes the user's windows.", ReadOnly, &[], json!({
            "screen": screen,
            "instance": text("Only this widget (instance id from get_desk)."),
        })),
        tool("set_screen_url", "Show a web page on a screen, or go back to the built-in page with url empty.", Changes, &[], json!({
            "screen": screen,
            "url": text("http(s) URL, localhost or a file path. Empty = built-in page."),
        })),
        tool("activate_profile", "Switch the active profile (page, widgets and URLs change together). Screens and desks with their own profile keep it.", Changes, &["profile"], json!({
            "profile": text("Profile id or name."),
        })),
        tool("create_backup", "Save a backup now. Without folder, it goes to the one chosen in DeskWeb › Settings › Backup › Automatic; if there is none, ask the user which folder to use and pass it. It never includes accounts, and old files are not deleted.", Changes, &[], json!({
            "folder": text("Existing folder, full path or starting with ~/. Used only for this backup. Pass it only if the user named it."),
        })),
    ];
    all.into_iter().filter(|t| is_allowed(t["name"].as_str().unwrap_or_default(), settings)).collect()
}

fn call(name: &str, args: &Value, desk: &dyn Desk) -> ActionResult<Reply> {
    if !is_allowed(name, &desk.settings()) {
        return Err("This tool is turned off in DeskWeb › Settings › MCP.".into());
    }
    let optional = |key: &str| args[key].as_str().filter(|v| !v.trim().is_empty());
    let required = |key: &str| optional(key).ok_or_else(|| format!("Missing {key}"));
    // O agente pode mandar o número da tela sem aspas.
    let screen = args["screen"].as_u64().map(|n| n.to_string()).or_else(|| optional("screen").map(str::to_owned));
    let screen = screen.as_deref();
    let pretty = |value: Value| format!("{value:#}");
    if name == "take_screenshot" {
        return desk.take_photo(screen, optional("instance")).map(Reply::Image);
    }
    Ok(Reply::Text(match name {
        "get_desk" => pretty(desk.describe()),
        "post_card" => {
            let input = CardInput::parse(args).map_err(|error| format!("Invalid card: {error:?}"))?;
            let source = input.source.or_else(|| Some("MCP".into()));
            pretty(json!({ "id": desk.post_card(CardInput { source, ..input }).id, "posted": true }))
        }
        "remove_card" => {
            let id = required("id")?;
            if !desk.remove_card(id) {
                return Err(format!("No card with id {id}"));
            }
            pretty(json!({ "removed": id }))
        }
        "wait_for_answer" => pretty(wait_for_answer(required("id")?, args["seconds"].as_f64().unwrap_or(50.0), desk)?),
        "get_widget_guide" => desk.widget_guide(),
        "read_widget" => desk.read_widget(required("id")?)?,
        "save_widget" => {
            let (source, replacing, name) = (required("source")?, optional("replace"), optional("name").unwrap_or_default());
            if replacing.is_none() && name.is_empty() {
                return Err("Give a name for a new widget".into());
            }
            let saved = desk.save_widget(name, source, replacing)?;
            let mut result = json!({ "id": saved.id, "file": saved.file, "compiled": saved.error.is_none() });
            if let Some(error) = saved.error {
                result["error"] = error.into();
                return Err(pretty(result));
            }
            pretty(result)
        }
        "add_widget_to_screen" => {
            let options: Option<&Map<String, Value>> = args["options"].as_object();
            pretty(desk.add_widget(required("widget")?, screen, options)?)
        }
        "remove_widget_from_screen" => {
            desk.remove_widget(required("instance")?, screen)?;
            pretty(json!({ "removed": true }))
        }
        "update_widget_on_screen" => {
            let number = |key: &str| args[key].as_i64();
            // Lista, objeto e null não são valor de opção.
            let mut options = args["options"].as_object().cloned().unwrap_or_default();
            options.retain(|_, value| value.is_string() || value.is_number() || value.is_boolean());
            let change = WidgetChange { options, x: number("x"), y: number("y"), w: number("w"), h: number("h") };
            pretty(desk.update_widget(required("instance")?, screen, &change)?)
        }
        "delete_widget" => {
            let id = required("id")?;
            desk.delete_widget(id)?;
            pretty(json!({ "deleted": id }))
        }
        "set_screen_url" => pretty(desk.set_screen_url(screen, optional("url"))?),
        "activate_profile" => pretty(desk.activate_profile(required("profile")?)?),
        "create_backup" => pretty(desk.create_backup(optional("folder"))?),
        _ => return Err(format!("Unknown tool: {name}")),
    }))
}

/// Os clientes desistem de uma chamada perto de um minuto: quem quiser esperar mais chama de novo.
fn wait_for_answer(id: &str, seconds: f64, desk: &dyn Desk) -> ActionResult {
    let end = Instant::now() + Duration::from_secs_f64(seconds.clamp(0.0, 50.0));
    loop {
        let card = desk.cards().into_iter().find(|c| c.id == id);
        let card = card.ok_or_else(|| format!("No card with id {id}: it expired or was removed"))?;
        if let Some(answer) = card.answer {
            return Ok(json!({ "answered": true, "answer": answer }));
        }
        if card.buttons.is_empty() {
            return Err("This card has no buttons".into());
        }
        if Instant::now() >= end {
            return Ok(json!({ "answered": false }));
        }
        std::thread::sleep(Duration::from_millis(300));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::local_api::tests::{FakeDesk, ask};

    fn rpc(desk: &FakeDesk, method: &str, params: Value) -> Value {
        ask(desk, "POST /mcp", &[], &json!({ "jsonrpc": "2.0", "id": 1, "method": method, "params": params }).to_string()).1
    }

    fn use_tool(desk: &FakeDesk, name: &str, args: Value) -> (String, bool) {
        let result = &rpc(desk, "tools/call", json!({ "name": name, "arguments": args }))["result"];
        (result["content"][0]["text"].as_str().unwrap().to_owned(), result["isError"] == true)
    }

    #[test]
    fn handshake() {
        let desk = FakeDesk::new();
        let version = |asked: &str| rpc(&desk, "initialize", json!({ "protocolVersion": asked }))["result"]["protocolVersion"].clone();
        assert_eq!(version("2025-03-26"), "2025-03-26");
        assert_eq!(version("1999-01-01"), VERSIONS[0]);
        assert_eq!(rpc(&desk, "nada/aqui", Value::Null)["error"]["code"], -32601);
        assert_eq!(ask(&desk, "POST /mcp", &[], r#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#).0, 202);
        assert_eq!(ask(&desk, "POST /mcp", &[], "oi").1["error"]["code"], -32700);
        assert_eq!(ask(&desk, "GET /mcp", &[], "").0, 405);
    }

    #[test]
    fn tools_follow_the_permissions() {
        let mut desk = FakeDesk::new();
        let names = |desk: &FakeDesk| rpc(desk, "tools/list", json!({}))["result"]["tools"].to_string();
        assert!(names(&desk).contains("post_card") && names(&desk).contains("save_widget"));
        assert!(!names(&desk).contains("set_screen_url"));
        assert!(use_tool(&desk, "create_backup", json!({})).0.contains("/copias/mesa.deskwebbackup"));
        assert!(use_tool(&desk, "create_backup", json!({ "folder": "/outra" })).0.contains("/outra/mesa"));
        (desk.settings.allow_screens, desk.settings.allow_widgets) = (true, false);
        assert!(names(&desk).contains("activate_profile") && !names(&desk).contains("save_widget"));
        assert!(use_tool(&desk, "save_widget", json!({ "name": "x", "source": "y" })).0.contains("turned off"));
    }

    #[test]
    fn waits_for_the_answer_of_a_card() {
        let desk = FakeDesk::new();
        use_tool(&desk, "post_card", json!({ "id": "q", "title": "Publicar?", "buttons": ["Sim", "Não"] }));
        assert!(use_tool(&desk, "wait_for_answer", json!({ "id": "q", "seconds": 0 })).0.contains("false"));
        std::thread::scope(|scope| {
            scope.spawn(|| {
                std::thread::sleep(Duration::from_millis(100));
                desk.inbox.lock().unwrap().answer("q", "Não", 1.0)
            });
            assert!(use_tool(&desk, "wait_for_answer", json!({ "id": "q", "seconds": 5 })).0.contains("Não"));
        });
        use_tool(&desk, "post_card", json!({ "id": "q", "title": "Só aviso" }));
        assert!(use_tool(&desk, "wait_for_answer", json!({ "id": "q" })).1);
        assert!(use_tool(&desk, "wait_for_answer", json!({ "id": "nada" })).1);
    }

    #[test]
    fn changes_deletes_and_photographs_widgets() {
        let mut desk = FakeDesk::new();
        let moved = use_tool(&desk, "update_widget_on_screen", json!({ "instance": "i", "x": 0, "options": { "cor": "azul", "lista": [1] } })).0;
        assert_eq!(serde_json::from_str::<Value>(&moved).unwrap(), json!({ "x": 0, "y": null, "options": { "cor": "azul" } }));
        assert!(!use_tool(&desk, "delete_widget", json!({ "id": "user:x" })).1);
        assert!(use_tool(&desk, "delete_widget", json!({ "id": "user:y" })).1);
        let photo = &rpc(&desk, "tools/call", json!({ "name": "take_screenshot" }))["result"]["content"][0];
        assert_eq!((&photo["mimeType"], &photo["data"]), (&json!("image/png"), &json!(STANDARD.encode("png"))));
        desk.settings.allow_widgets = false;
        for name in ["update_widget_on_screen", "delete_widget", "take_screenshot"] {
            assert!(use_tool(&desk, name, json!({ "id": "user:x", "instance": "i" })).0.contains("turned off"));
        }
    }

    #[test]
    fn cards_and_widgets() {
        let desk = FakeDesk::new();
        assert!(!use_tool(&desk, "post_card", json!({ "title": "Pronta", "id": "r" })).1);
        assert_eq!(desk.cards()[0].source.as_deref(), Some("MCP"));
        assert!(use_tool(&desk, "post_card", json!({ "text": "sem título" })).1);
        assert!(!use_tool(&desk, "remove_card", json!({ "id": "r" })).1);
        assert!(use_tool(&desk, "remove_card", json!({ "id": "r" })).1);

        let saved = use_tool(&desk, "save_widget", json!({ "name": "Dólar", "source": "<widget>{}</widget>" }));
        assert!(!saved.1 && saved.0.contains("user:dolar"));
        let broken = use_tool(&desk, "save_widget", json!({ "replace": "user:dolar", "source": "erro" }));
        assert!(broken.1 && broken.0.contains("Linha 3"));
        assert!(use_tool(&desk, "save_widget", json!({ "source": "x" })).1, "widget novo sem nome");
        assert!(use_tool(&desk, "read_widget", json!({ "id": "user:nada" })).0.contains("No widget"));
        assert!(use_tool(&desk, "add_widget_to_screen", json!({ "widget": "clock", "screen": 2 })).0.contains("\"screen\": \"2\""));
        assert_eq!(use_tool(&desk, "get_widget_guide", json!({})).0, "# Guia");
        assert!(use_tool(&desk, "get_desk", Value::Null).0.contains("screens"));
        assert!(use_tool(&desk, "outra", json!({})).1);
    }
}
