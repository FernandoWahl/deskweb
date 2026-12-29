//! Rotas da conexão local, as mesmas do Mac (LocalAPI.swift, docs/API.md). Todas, menos `/v1/health`, exigem o token.

use crate::agents::{AgentEvent, AgentSession, AgentSettings, EventError};
use crate::inbox::{Card, CardInput};
use crate::local_http::{Request, Response};
use crate::mcp;
use crate::ntfy::{Message, PublishError};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Map, Value, json};

/// Mensagem que volta para o agente.
pub type ActionResult<T = Value> = Result<T, String>;

pub struct SavedWidget {
    pub id: String,
    pub file: String,
    /// Erro de compilação, com a linha. O arquivo fica gravado mesmo assim, para o agente corrigir.
    pub error: Option<String>,
}

/// O que mudar num widget que já está na tela; o que faltar fica como está.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct WidgetChange {
    pub options: Map<String, Value>,
    pub x: Option<i64>,
    pub y: Option<i64>,
    pub w: Option<i64>,
    pub h: Option<i64>,
}

/// O que a conexão local lê e muda no app.
pub trait Desk {
    fn settings(&self) -> AgentSettings;
    fn receive(&self, event: AgentEvent);
    fn sessions(&self) -> Vec<AgentSession>;
    fn cards(&self) -> Vec<Card>;
    fn post_card(&self, input: CardInput) -> Card;
    fn remove_card(&self, id: &str) -> bool;
    fn clear_cards(&self);
    /// Telas, perfis, widgets, sessões e cards.
    fn describe(&self) -> Value;
    fn widget_guide(&self) -> String;
    fn read_widget(&self, id: &str) -> ActionResult<String>;
    fn save_widget(&self, name: &str, source: &str, replacing: Option<&str>) -> ActionResult<SavedWidget>;
    fn add_widget(&self, widget: &str, screen: Option<&str>, options: Option<&Map<String, Value>>) -> ActionResult;
    fn remove_widget(&self, instance: &str, screen: Option<&str>) -> ActionResult<()>;
    fn delete_widget(&self, id: &str) -> ActionResult<()>;
    fn update_widget(&self, instance: &str, screen: Option<&str>, change: &WidgetChange) -> ActionResult;
    /// PNG da tela, ou só de um widget dela.
    fn take_photo(&self, screen: Option<&str>, instance: Option<&str>) -> ActionResult<Vec<u8>>;
    fn set_screen_url(&self, screen: Option<&str>, url: Option<&str>) -> ActionResult;
    fn activate_profile(&self, profile: &str) -> ActionResult;
    /// Sem `folder`, na pasta do backup automático.
    fn create_backup(&self, folder: Option<&str>) -> ActionResult;
}

pub struct LocalApi {
    pub port: u16,
    pub token: String,
    pub version: &'static str,
}

impl LocalApi {
    pub fn answer(&self, request: &Request, desk: &dyn Desk) -> Response {
        // Só programas deste computador: `Host` local (contra DNS rebinding) e sem `Origin` (contra sites abertos).
        if !request.header("host").is_none_or(|host| self.is_local(host)) {
            return Response::error(403, "Host not allowed");
        }
        if request.header("origin").is_some_and(|origin| !origin.is_empty()) {
            return Response::error(403, "Browser requests are not allowed");
        }
        if request.path == "/v1/health" {
            return Response::json(&json!({ "ok": true, "service": "deskweb" }));
        }
        if !self.is_authorized(request) {
            return Response::error(401, "Missing or wrong token (Authorization: Bearer <token>)").with("WWW-Authenticate", "Bearer");
        }
        let done = || Response::json(&json!({ "ok": true }));
        match (request.method.as_str(), request.path.trim_start_matches('/').split('/').collect::<Vec<_>>().as_slice()) {
            ("POST", ["v1", "agents", "events"]) => receive(request, desk),
            ("GET", ["v1", "agents"]) => Response::json(&json!({ "sessions": desk.sessions() })),
            ("GET", ["v1", "cards"]) => Response::json(&json!({ "cards": desk.cards() })),
            ("POST", ["v1", "cards"]) => {
                match serde_json::from_slice(&request.body).map_or_else(|_| CardInput::parse(&Value::Null), |json| CardInput::parse(&json)) {
                    Ok(input) => Response::json(&json!({ "ok": true, "id": desk.post_card(input).id })),
                    Err(error) => Response::error(400, &format!("Invalid card: {error:?}")),
                }
            }
            ("DELETE", ["v1", "cards"]) => {
                desk.clear_cards();
                done()
            }
            ("DELETE", ["v1", "cards", id @ ..]) => {
                let id = id.join("/");
                if desk.remove_card(&id) { done() } else { Response::error(404, &format!("No card with id {id}")) }
            }
            ("POST", ["v1", "ntfy"] | ["v1", "ntfy", ""]) => publish(None, request, desk),
            ("POST" | "PUT", ["v1", "ntfy", topic @ ..]) if !topic.is_empty() => publish(Some(&topic.join("/")), request, desk),
            ("POST", ["mcp"]) => match mcp::answer(&request.body, desk, self.version) {
                Some(reply) => Response::json(&reply),
                None => Response::empty(202),
            },
            (_, ["mcp"]) => Response::empty(405).with("Allow", "POST"),
            (_, ["v1", "agents"] | ["v1", "agents", "events"] | ["v1", "cards"] | ["v1", "ntfy", ..]) => {
                Response::error(405, "Method not allowed")
            }
            _ => Response::error(404, "Not found"),
        }
    }

    fn is_local(&self, host: &str) -> bool {
        ["127.0.0.1", "localhost", "[::1]"].iter().any(|name| host.eq_ignore_ascii_case(&format!("{name}:{}", self.port)))
    }

    fn is_authorized(&self, request: &Request) -> bool {
        let given = match request.header("authorization").and_then(|a| a.split_once(' ')) {
            Some((kind, token)) if kind.eq_ignore_ascii_case("bearer") => token.trim().to_owned(),
            // Clientes do ntfy (`curl -u :<token>`): o token vai como senha, com qualquer usuário.
            Some((kind, text)) if kind.eq_ignore_ascii_case("basic") => {
                let decoded = String::from_utf8(STANDARD.decode(text.trim()).unwrap_or_default()).unwrap_or_default();
                decoded.split_once(':').map(|(_, password)| password.to_owned()).unwrap_or_default()
            }
            _ => request.header("x-deskweb-token").unwrap_or_default().to_owned(),
        };
        !self.token.is_empty() && same_text(&given, &self.token)
    }
}

/// Leva o mesmo tempo com qualquer diferença: o tempo não conta quantas letras acertaram.
fn same_text(a: &str, b: &str) -> bool {
    a.len() == b.len() && a.bytes().zip(b.bytes()).fold(0, |diff, (x, y)| diff | (x ^ y)) == 0
}

/// Nome de programa que cabe em `AgentSession::app`.
fn program(name: &str) -> Option<String> {
    let valid = (3..=200).contains(&name.len()) && name.contains('.');
    (valid && name.chars().all(|c| c.is_alphanumeric() || " .-_".contains(c))).then(|| name.to_owned())
}

fn receive(request: &Request, desk: &dyn Desk) -> Response {
    let cwd = request.header("x-deskweb-cwd");
    match AgentEvent::parse(&request.body, request.query("source"), request.query("event"), cwd) {
        Ok(event) => {
            desk.receive(AgentEvent { app: request.header("x-deskweb-app").and_then(program), ..event });
            Response::json(&json!({ "ok": true }))
        }
        Err(EventError::Unknown(name)) => Response::json(&json!({ "ok": true, "ignored": name })),
        Err(error) => Response::error(400, &format!("Invalid event: {error:?}")),
    }
}

/// O tempo na mesa é extra do DeskWeb: `X-DeskWeb-TTL` ou `?ttl=`, em segundos.
fn publish(topic: Option<&str>, request: &Request, desk: &dyn Desk) -> Response {
    match Message::publish(topic, request) {
        Ok(message) => {
            let ttl = request.header("x-deskweb-ttl").or(request.query("ttl")).and_then(|t| t.parse().ok());
            let card = desk.post_card(message.card(ttl));
            Response::json(&json!({ "id": card.id, "event": "message", "topic": message.topic, "ok": true }))
        }
        Err(PublishError::BadTopic) => Response::error(400, "Invalid topic (letters, digits, - and _, up to 64)"),
        Err(PublishError::BadPriority(p)) => Response::error(400, &format!("Invalid priority: {p} (1-5, min, low, default, high, max)")),
        Err(PublishError::NotJson) => Response::error(400, "Invalid JSON (POST /v1/ntfy expects {\"topic\", \"message\", ...})"),
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::agents::AgentStore;
    use crate::inbox::{Inbox, Level};
    use std::sync::Mutex;

    /// App de mentira para a API e o MCP.
    pub struct FakeDesk {
        pub settings: AgentSettings,
        pub store: Mutex<AgentStore>,
        pub inbox: Mutex<Inbox>,
    }

    impl FakeDesk {
        pub fn new() -> Self {
            Self { settings: AgentSettings::from_value(&Value::Null), store: Mutex::default(), inbox: Mutex::default() }
        }
    }

    impl Desk for FakeDesk {
        fn settings(&self) -> AgentSettings {
            self.settings.clone()
        }
        fn receive(&self, event: AgentEvent) {
            self.store.lock().unwrap().apply(event, 1.0);
        }
        fn sessions(&self) -> Vec<AgentSession> {
            self.store.lock().unwrap().board(&[])
        }
        fn cards(&self) -> Vec<Card> {
            self.inbox.lock().unwrap().sorted()
        }
        fn post_card(&self, input: CardInput) -> Card {
            self.inbox.lock().unwrap().upsert(input, 1.0)
        }
        fn remove_card(&self, id: &str) -> bool {
            self.inbox.lock().unwrap().remove(id)
        }
        fn clear_cards(&self) {
            self.inbox.lock().unwrap().clear();
        }
        fn describe(&self) -> Value {
            json!({ "screens": [{ "index": 1 }] })
        }
        fn widget_guide(&self) -> String {
            "# Guia".into()
        }
        fn read_widget(&self, id: &str) -> ActionResult<String> {
            Err(format!("No widget with id {id}"))
        }
        fn save_widget(&self, _: &str, source: &str, _: Option<&str>) -> ActionResult<SavedWidget> {
            let error = source.contains("erro").then(|| "Linha 3: falta }".to_owned());
            Ok(SavedWidget { id: "user:dolar".into(), file: "dolar.widget.vue".into(), error })
        }
        fn add_widget(&self, _: &str, screen: Option<&str>, _: Option<&Map<String, Value>>) -> ActionResult {
            Ok(json!({ "instance": "i1", "screen": screen }))
        }
        fn remove_widget(&self, _: &str, _: Option<&str>) -> ActionResult<()> {
            Ok(())
        }
        fn delete_widget(&self, id: &str) -> ActionResult<()> {
            if id == "user:x" { Ok(()) } else { Err(format!("No widget with id {id}")) }
        }
        fn update_widget(&self, _: &str, _: Option<&str>, change: &WidgetChange) -> ActionResult {
            Ok(json!({ "x": change.x, "y": change.y, "options": change.options }))
        }
        fn take_photo(&self, _: Option<&str>, _: Option<&str>) -> ActionResult<Vec<u8>> {
            Ok(b"png".to_vec())
        }
        fn set_screen_url(&self, _: Option<&str>, url: Option<&str>) -> ActionResult {
            Ok(json!({ "url": url }))
        }
        fn activate_profile(&self, profile: &str) -> ActionResult {
            Ok(json!({ "activeProfile": profile }))
        }
        fn create_backup(&self, folder: Option<&str>) -> ActionResult {
            Ok(json!({ "file": format!("{}/mesa.deskwebbackup", folder.unwrap_or("/copias")) }))
        }
    }

    /// Com o token certo, a não ser que `headers` traga outro.
    pub fn ask(desk: &FakeDesk, line: &str, headers: &[(&str, &str)], body: &str) -> (u16, Value) {
        let api = LocalApi { port: 47823, token: "segredo".into(), version: "1.0" };
        let all: Vec<_> = [("Host", "127.0.0.1:47823"), ("Authorization", "Bearer segredo")].iter().chain(headers).copied().collect();
        let response = api.answer(&Request::test(line, &all, body), desk);
        (response.status, response.body.map_or(Value::Null, |b| serde_json::from_str(&b).unwrap()))
    }

    #[test]
    fn only_local_programs_with_the_token() {
        let desk = FakeDesk::new();
        let status = |headers: &[(&str, &str)]| ask(&desk, "GET /v1/cards", headers, "").0;
        assert_eq!(status(&[]), 200);
        assert_eq!(status(&[("Authorization", "")]), 401);
        assert_eq!(status(&[("Authorization", "Bearer errado!")]), 401);
        assert_eq!(status(&[("Authorization", ""), ("X-DeskWeb-Token", "segredo")]), 200);
        assert_eq!(status(&[("Host", "evil.com:47823")]), 403);
        assert_eq!(status(&[("Origin", "https://evil.com")]), 403);
        assert_eq!(status(&[("Authorization", &format!("Basic {}", STANDARD.encode(":segredo")))]), 200);
        assert_eq!(status(&[("Authorization", "Basic %%%")]), 401);
        assert_eq!(ask(&desk, "GET /v1/health", &[("Authorization", "")], "").0, 200);
        let open = LocalApi { port: 47823, token: String::new(), version: "1.0" };
        assert_eq!(open.answer(&Request::test("GET /v1/cards", &[("Authorization", "Bearer ")], ""), &desk).status, 401);
    }

    #[test]
    fn agent_events() {
        let desk = FakeDesk::new();
        let send = |line: &str, app: &str, body: &str| ask(&desk, line, &[("X-DeskWeb-Cwd", "C:\\relatórios"), ("X-DeskWeb-App", app)], body);
        assert_eq!(send("POST /v1/agents/events?source=agy&event=PreInvocation", "Code.exe", r#"{"conversation_id":"g1"}"#).0, 200);
        send("POST /v1/agents/events?source=agy&event=Stop", "..\\x|y.exe", r#"{"conversation_id":"g1"}"#);
        let session = desk.sessions()[0].clone();
        assert_eq!((session.id.as_str(), session.project.as_str(), session.app.as_deref()), ("agy:g1", "relatórios", Some("Code.exe")));
        assert_eq!(send("POST /v1/agents/events?source=agy&event=Outro", "", "{}").1["ignored"], "Outro");
        assert_eq!(send("POST /v1/agents/events?source=claude", "", "{}").0, 400);
        assert_eq!(ask(&desk, "GET /v1/agents", &[], "").1["sessions"][0]["state"], "done");
    }

    #[test]
    fn cards() {
        let desk = FakeDesk::new();
        assert_eq!(ask(&desk, "POST /v1/cards", &[], r#"{"title":"Deploy","id":"d/1"}"#).1["id"], "d/1");
        assert_eq!(ask(&desk, "POST /v1/cards", &[], r#"{"text":"sem título"}"#).0, 400);
        assert_eq!(ask(&desk, "POST /v1/cards", &[], "oi").0, 400);
        assert_eq!(ask(&desk, "GET /v1/cards", &[], "").1["cards"].as_array().unwrap().len(), 1);
        assert_eq!(ask(&desk, "DELETE /v1/cards/d/1", &[], "").0, 200);
        assert_eq!(ask(&desk, "DELETE /v1/cards/d1", &[], "").0, 404);
        assert_eq!(ask(&desk, "DELETE /v1/cards", &[], "").0, 200);
        assert_eq!(ask(&desk, "PUT /v1/cards", &[], "").0, 405);
        assert_eq!(ask(&desk, "GET /nada", &[], "").0, 404);
    }

    #[test]
    fn ntfy_messages_become_cards() {
        let desk = FakeDesk::new();
        let headers = [("X-Title", "Backup atrasado"), ("X-Priority", "4"), ("X-Click", "https://x.com")];
        assert_eq!(ask(&desk, "POST /v1/ntfy/backup", &headers, "Último há 3 dias").1["topic"], "backup");
        let card = desk.cards()[0].clone();
        assert_eq!((card.title.as_str(), card.text.as_deref(), card.level), ("Backup atrasado", Some("Último há 3 dias"), Level::Warning));
        assert_eq!((card.source.as_deref(), card.url.as_deref(), card.expires), (Some("ntfy · backup"), Some("https://x.com/"), None));

        desk.clear_cards();
        assert_eq!(ask(&desk, "POST /v1/ntfy?ttl=60", &[], r#"{"topic":"ci","message":"verde","tags":["white_check_mark"]}"#).0, 200);
        assert_eq!((desk.cards()[0].level, desk.cards()[0].expires), (Level::Ok, Some(60_001.0)));
        assert_eq!(ask(&desk, "PUT /v1/ntfy/ci", &[], "").0, 200);
        assert!(desk.cards().iter().any(|c| c.text.as_deref() == Some("triggered")));
        assert_eq!(ask(&desk, "POST /v1/ntfy/a/b", &[], "x").0, 400);
        assert_eq!(ask(&desk, "POST /v1/ntfy/a?p=9", &[], "x").0, 400);
        assert_eq!(ask(&desk, "POST /v1/ntfy", &[], "não é json").0, 400);
        assert_eq!(ask(&desk, "GET /v1/ntfy/ci", &[], "").0, 405);
    }
}
