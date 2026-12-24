//! Agentes de IA na mesa: ajustes da conexão local, eventos de cada agente e as sessões (Agents.swift).

use percent_encoding::percent_decode_str;
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Milissegundos desde 1970, como `Date.now()`.
pub type Millis = f64;

pub fn now_millis() -> Millis {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0.0, |t| t.as_millis() as f64)
}

/// Ajustes › Agentes de IA.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AgentSettings {
    /// Desligado, nada escuta na rede.
    pub enabled: bool,
    pub port: u16,
    /// Exigido em toda chamada. Vazio: gerado ao ligar.
    pub token: String,
    /// Sessões terminadas somem depois deste tempo.
    pub forget_after_minutes: u32,
    pub allow_cards: bool,
    pub allow_widgets: bool,
    /// Trocar a URL das telas e o perfil.
    pub allow_screens: bool,
}

impl AgentSettings {
    pub const DEFAULT_PORT: u16 = 47823;
    pub const FIRST_PORT: u16 = 1024;

    /// O que falta ou não serve fica no padrão.
    pub fn from_value(value: &Value) -> Self {
        let flag = |key: &str, default| value[key].as_bool().unwrap_or(default);
        let port = value["port"].as_u64().and_then(|p| u16::try_from(p).ok()).filter(|p| *p >= Self::FIRST_PORT);
        Self {
            enabled: flag("enabled", false),
            port: port.unwrap_or(Self::DEFAULT_PORT),
            token: value["token"].as_str().unwrap_or_default().to_owned(),
            forget_after_minutes: value["forgetAfterMinutes"].as_u64().map_or(30, |m| m.clamp(1, 100_000) as u32),
            allow_cards: flag("allowCards", true),
            allow_widgets: flag("allowWidgets", true),
            allow_screens: flag("allowScreens", false),
        }
    }

    /// "dw_" e 32 caracteres hexadecimais aleatórios.
    pub fn new_token() -> String {
        let mut bytes = [0u8; 16];
        getrandom::fill(&mut bytes).expect("o sistema não deu números aleatórios");
        bytes.iter().fold("dw_".to_owned(), |token, byte| token + &format!("{byte:02x}"))
    }
}

/// O que o agente está fazendo, para quem olha a mesa. Na ordem em que aparecem.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum AgentState {
    /// Pediu permissão ou espera resposta.
    Waiting,
    Working,
    Error,
    /// Terminou a vez.
    Done,
    /// Sessão aberta, sem pedido ainda.
    Idle,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct AgentSession {
    /// "<fonte>:<id da sessão>"
    pub id: String,
    pub source: String,
    /// Nome da pasta do projeto.
    pub project: String,
    pub cwd: Option<String>,
    pub state: AgentState,
    pub detail: Option<String>,
    /// Desde quando está no estado atual.
    pub since: Millis,
    pub updated: Millis,
    /// Programa em que o agente roda ("WindowsTerminal.exe").
    pub app: Option<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Change {
    State(AgentState),
    /// Só mostra que a sessão continua viva.
    Touch,
    End,
}

/// Um evento já traduzido do formato de cada agente.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AgentEvent {
    pub source: String,
    pub session: String,
    pub cwd: Option<String>,
    pub project: Option<String>,
    pub change: Change,
    pub detail: Option<String>,
    pub app: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum EventError {
    NotJson,
    Missing(&'static str),
    /// Não muda nada na mesa.
    Unknown(String),
}

impl AgentEvent {
    /// Lê o corpo de `POST /v1/agents/events`. Sem `source` conhecida, é o formato próprio do DeskWeb:
    /// `{source, session, project?, cwd?, state, detail?}`. `event` e `cwd` vêm do hook, para os agentes que não os
    /// mandam no JSON.
    pub fn parse(body: &[u8], source: Option<&str>, event: Option<&str>, cwd: Option<&str>) -> Result<Self, EventError> {
        let json: Value = serde_json::from_slice(body).ok().filter(Value::is_object).ok_or(EventError::NotJson)?;
        match source {
            Some("claude") => claude(&json),
            Some("codex") => codex(&json),
            Some("cursor") => cursor(&json, event, cwd),
            Some("agy") => antigravity(&json, event, cwd),
            _ => native(&json),
        }
    }

    fn new(source: &str, session: String, cwd: Option<String>, (change, detail): (Change, Option<String>)) -> Self {
        let detail = detail.map(|d| clip(&d));
        Self { source: source.into(), session, cwd, project: None, change, detail, app: None }
    }
}

use AgentState::{Done, Error, Idle, Waiting, Working};
use Change::{End, State, Touch};

/// Hooks do Claude Code: o JSON que o hook recebe, sem mudar nada.
fn claude(json: &Value) -> Result<AgentEvent, EventError> {
    let session = text(json, &["session_id"]).ok_or(EventError::Missing("session_id"))?;
    let name = text(json, &["hook_event_name"]).ok_or(EventError::Missing("hook_event_name"))?;
    let what = match name.as_str() {
        "SessionStart" => (State(Idle), None),
        "UserPromptSubmit" => (State(Working), text(json, &["prompt"])),
        "PreToolUse" => (State(Working), describe_tool(text(json, &["tool_name"]), &json["tool_input"])),
        "PostToolUse" | "SubagentStop" | "PreCompact" => (Touch, None),
        "Notification" => (State(Waiting), text(json, &["message"])),
        "Stop" => (State(Done), None),
        "StopFailure" => (State(Error), text(json, &["error", "message"])),
        "SessionEnd" => (End, None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent::new("claude", session, text(json, &["cwd"]), what))
}

/// `notify` do Codex, ao terminar a vez.
fn codex(json: &Value) -> Result<AgentEvent, EventError> {
    let kind = text(json, &["type"]).unwrap_or_default();
    if kind != "agent-turn-complete" {
        return Err(EventError::Unknown(kind));
    }
    let session = text(json, &["thread-id", "thread_id", "session-id"]).unwrap_or_else(|| "codex".into());
    let what = (State(Done), text(json, &["last-assistant-message"]));
    Ok(AgentEvent::new("codex", session, text(json, &["cwd"]), what))
}

/// Hooks do Cursor (editor e `cursor-agent`).
fn cursor(json: &Value, event: Option<&str>, cwd: Option<&str>) -> Result<AgentEvent, EventError> {
    let name = text(json, &["hook_event_name"]).or(given(event)).ok_or(EventError::Missing("hook_event_name"))?;
    let session = text(json, &["conversation_id", "session_id"]).unwrap_or_else(|| "cursor".into());
    let folder = text(json, &["cwd"]).or_else(|| first_folder(json, &["workspace_roots"])).or(given(cwd));
    let what = match name.as_str() {
        "sessionStart" => (State(Idle), None),
        "beforeSubmitPrompt" => (State(Working), text(json, &["prompt"])),
        "preToolUse" => (State(Working), describe_tool(text(json, &["tool_name"]), &json["tool_input"])),
        "beforeShellExecution" => (State(Working), text(json, &["command"]).map(|c| format!("Shell: {c}"))),
        "postToolUse" | "postToolUseFailure" | "afterShellExecution" | "afterFileEdit" | "afterAgentResponse" => (Touch, None),
        "stop" => (State(if json["status"] == "error" { Error } else { Done }), None),
        "sessionEnd" => (End, None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent::new("cursor", session, folder, what))
}

/// Hooks do Antigravity. O nome do evento vem do comando do hook: o JSON pode não trazer.
fn antigravity(json: &Value, event: Option<&str>, cwd: Option<&str>) -> Result<AgentEvent, EventError> {
    let name = given(event).or_else(|| text(json, &["hook_event_name", "hookEventName"])).ok_or(EventError::Missing("event"))?;
    let session = text(json, &["conversation_id", "conversationId", "session_id", "sessionId"]).unwrap_or_else(|| "agy".into());
    let folder = text(json, &["cwd"])
        .or_else(|| first_folder(json, &["workspace_paths", "workspacePaths", "workspace_uris", "workspaceUris"]))
        .or_else(|| folder_path(&text(json, &["workspace_uri", "workspaceUri"])?))
        .or(given(cwd));
    let what = match name.as_str() {
        "PreInvocation" => (State(Working), text(json, &["prompt", "user_prompt", "userPrompt"])),
        "PreToolUse" => {
            let input = ["tool_input", "toolInput", "args", "arguments"].iter().map(|k| &json[*k]).find(|v| !v.is_null());
            (State(Working), describe_tool(text(json, &["tool_name", "toolName", "name"]), input.unwrap_or(&Value::Null)))
        }
        "PostToolUse" | "PostInvocation" => (Touch, None),
        "Stop" => (State(Done), None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent::new("agy", session, folder, what))
}

/// Formato próprio, para qualquer outro agente ou script.
fn native(json: &Value) -> Result<AgentEvent, EventError> {
    let source = text(json, &["source"]).ok_or(EventError::Missing("source"))?;
    let session = text(json, &["session"]).ok_or(EventError::Missing("session"))?;
    let state = json["state"].as_str().ok_or(EventError::Missing("state"))?;
    let change = match state {
        "end" => End,
        _ => State(serde_json::from_value(json["state"].clone()).map_err(|_| EventError::Unknown(state.into()))?),
    };
    let source: String = source.chars().take(30).collect();
    let event = AgentEvent::new(&source, session, text(json, &["cwd"]), (change, text(json, &["detail"])));
    Ok(AgentEvent { project: text(json, &["project"]), ..event })
}

/// O primeiro texto não vazio entre as chaves, na ordem.
fn text(json: &Value, keys: &[&str]) -> Option<String> {
    keys.iter().find_map(|key| given(json[*key].as_str()))
}

fn given(text: Option<&str>) -> Option<String> {
    text.filter(|t| !t.is_empty()).map(str::to_owned)
}

fn first_folder(json: &Value, keys: &[&str]) -> Option<String> {
    keys.iter().find_map(|key| folder_path(json[*key][0].as_str()?))
}

/// `file:///C:/loja` → `C:/loja`; caminho comum fica como está.
fn folder_path(text: &str) -> Option<String> {
    let has_drive = |t: &str| t.as_bytes().get(1) == Some(&b':') && t.as_bytes()[0].is_ascii_alphabetic();
    if let Some(address) = text.strip_prefix("file://") {
        let path = percent_decode_str(address).decode_utf8().ok()?.into_owned();
        return Some(match path.strip_prefix('/') {
            Some(rest) if has_drive(rest) => rest.to_owned(),
            _ => path,
        });
    }
    (text.starts_with('/') || text.starts_with("\\\\") || has_drive(text)).then(|| text.to_owned())
}

fn last_part(path: &str) -> &str {
    path.trim_end_matches(['/', '\\']).rsplit(['/', '\\']).next().unwrap_or(path)
}

/// "Bash: cargo test", "Edit: App.vue", ou só o nome da ferramenta.
fn describe_tool(name: Option<String>, input: &Value) -> Option<String> {
    let name = name?;
    let detail = text(input, &["command"])
        .or_else(|| text(input, &["file_path", "path"]).map(|p| last_part(&p).to_owned()))
        .or_else(|| text(input, &["pattern", "url"]));
    Some(detail.map_or(name.clone(), |d| format!("{name}: {d}")))
}

/// Uma linha, até 160 caracteres.
fn clip(text: &str) -> String {
    let line = text.lines().find(|l| !l.is_empty()).unwrap_or_default().trim();
    if line.chars().count() > 160 { line.chars().take(159).chain(['…']).collect() } else { line.to_owned() }
}

/// As sessões, na memória. O app grava em arquivo para sobreviver ao reinício.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct AgentStore {
    sessions: Vec<AgentSession>,
}

impl AgentStore {
    /// Devolve se algo mudou.
    pub fn apply(&mut self, event: AgentEvent, now: Millis) -> bool {
        let id = format!("{}:{}", event.source, event.session);
        let index = self.sessions.iter().position(|s| s.id == id);
        let state = match (event.change, index) {
            (State(state), _) => state,
            (End, Some(index)) => {
                self.sessions.remove(index);
                return true;
            }
            (Touch, Some(index)) => {
                let session = &mut self.sessions[index];
                session.updated = now;
                session.app = event.app.or(session.app.take());
                return true;
            }
            (End | Touch, None) => return false,
        };
        let project = event.project.or_else(|| event.cwd.as_deref().map(|c| last_part(c).to_owned())).unwrap_or(event.source.clone());
        let detail = event.detail.filter(|d| !d.is_empty());
        let Some(session) = index.map(|i| &mut self.sessions[i]) else {
            let AgentEvent { source, cwd, app, .. } = event;
            self.sessions.push(AgentSession { id, source, project, cwd, state, detail, since: now, updated: now, app });
            return true;
        };
        if session.state != state {
            session.since = now;
        }
        session.state = state;
        // Sem detalhe novo fica o último (o pedido ou a ferramenta); só a espera sem motivo o apaga.
        if detail.is_some() || state == Waiting {
            session.detail = detail;
        }
        if event.cwd.is_some() {
            session.cwd = event.cwd;
            session.project = project;
        }
        session.app = event.app.or(session.app.take());
        session.updated = now;
        true
    }

    /// Tira as que acabaram há mais de `minutes`, e qualquer uma sem evento há 12 horas (agente fechado sem avisar).
    pub fn expire(&mut self, now: Millis, minutes: u32) -> bool {
        const ABANDONED: Millis = 12.0 * 3_600_000.0;
        let before = self.sessions.len();
        self.sessions.retain(|session| {
            let quiet = now - session.updated;
            let finished = matches!(session.state, Done | Idle | Error);
            quiet <= ABANDONED && !(finished && quiet > f64::from(minutes) * 60_000.0)
        });
        self.sessions.len() != before
    }

    /// Quem espera a pessoa primeiro; no mesmo estado, os mais recentes.
    pub fn sorted(&self) -> Vec<AgentSession> {
        let mut sessions = self.sessions.clone();
        sessions.sort_by(|a, b| a.state.cmp(&b.state).then(b.since.total_cmp(&a.since)));
        sessions
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn parse(body: Value, source: Option<&str>) -> Result<AgentEvent, EventError> {
        AgentEvent::parse(body.to_string().as_bytes(), source, None, None)
    }

    fn with(mut body: Value, extra: Value) -> Value {
        body.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
        body
    }

    #[test]
    fn claude_hooks_become_states() {
        let claude = |name: &str, extra: Value| {
            parse(with(json!({ "session_id": "abc", "cwd": "C:\\Codes\\loja", "hook_event_name": name }), extra), Some("claude")).unwrap()
        };
        assert_eq!(claude("SessionStart", json!({})).change, State(Idle));
        assert_eq!(claude("UserPromptSubmit", json!({ "prompt": "Corrige o teste\nsegunda" })).detail.unwrap(), "Corrige o teste");
        let tool = |name: &str, input: Value| claude("PreToolUse", json!({ "tool_name": name, "tool_input": input })).detail.unwrap();
        assert_eq!(tool("Bash", json!({ "command": "cargo test" })), "Bash: cargo test");
        assert_eq!(tool("Edit", json!({ "file_path": "C:\\a\\App.vue" })), "Edit: App.vue");
        assert_eq!(tool("Task", Value::Null), "Task");
        assert_eq!(claude("Notification", json!({ "message": "x" })).change, State(Waiting));
        assert_eq!(claude("Stop", json!({})).change, State(Done));
        assert_eq!(claude("PostToolUse", json!({})).change, Touch);
        assert_eq!(claude("SessionEnd", json!({})).change, End);
        let long = claude("UserPromptSubmit", json!({ "prompt": "á".repeat(300) })).detail.unwrap();
        assert_eq!((long.chars().count(), long.chars().last()), (160, Some('…')));
    }

    #[test]
    fn invalid_events_say_what_is_wrong() {
        assert_eq!(parse(json!({ "session_id": "a", "hook_event_name": "Nova" }), Some("claude")), Err(EventError::Unknown("Nova".into())));
        assert_eq!(parse(json!({ "hook_event_name": "Stop" }), Some("claude")), Err(EventError::Missing("session_id")));
        assert_eq!(AgentEvent::parse(b"oi", Some("claude"), None, None), Err(EventError::NotJson));
        assert_eq!(parse(json!({ "type": "other" }), Some("codex")), Err(EventError::Unknown("other".into())));
        assert_eq!(parse(json!({}), Some("agy")), Err(EventError::Missing("event")));
    }

    #[test]
    fn codex_cursor_and_antigravity() {
        let done = parse(json!({ "type": "agent-turn-complete", "thread-id": "t1", "last-assistant-message": "ok" }), Some("codex")).unwrap();
        assert_eq!((done.session.as_str(), done.change, done.detail.as_deref()), ("t1", State(Done), Some("ok")));

        let cursor = |name: &str, extra: Value| {
            let body = json!({ "conversation_id": "c1", "hook_event_name": name, "workspace_roots": ["/c:/Users/eu/loja", "x"] });
            parse(with(body, extra), Some("cursor")).unwrap()
        };
        assert_eq!(cursor("beforeShellExecution", json!({ "command": "npm test" })).detail.unwrap(), "Shell: npm test");
        assert_eq!(cursor("stop", json!({ "status": "error" })).change, State(Error));
        assert_eq!(cursor("stop", json!({})).cwd.unwrap(), "/c:/Users/eu/loja");

        let agy = |event, body: Value| AgentEvent::parse(body.to_string().as_bytes(), Some("agy"), Some(event), Some("C:\\script")).unwrap();
        assert_eq!(agy("PreInvocation", json!({ "prompt": "Gera" })).cwd.unwrap(), "C:\\script");
        assert_eq!(agy("PreToolUse", json!({ "toolName": "run", "toolInput": { "command": "ls" } })).detail.unwrap(), "run: ls");
        let stop = agy("Stop", json!({ "workspace_uri": "file:///C:/eu/rel%C3%A1torios" }));
        assert_eq!((stop.session.as_str(), stop.cwd.as_deref()), ("agy", Some("C:/eu/relátorios")));
    }

    #[test]
    fn own_format() {
        let event = parse(json!({ "source": "x", "session": "s", "project": "loja", "state": "working" }), None).unwrap();
        assert_eq!((event.project.as_deref(), event.change), (Some("loja"), State(Working)));
        assert_eq!(parse(json!({ "source": "x", "session": "s", "state": "end" }), None).unwrap().change, End);
        assert_eq!(parse(json!({ "source": "x", "session": "s", "state": "dormindo" }), None), Err(EventError::Unknown("dormindo".into())));
    }

    fn event(change: Change, detail: Option<&str>, session: &str) -> AgentEvent {
        AgentEvent::new("claude", session.into(), Some("C:\\p\\loja\\".into()), (change, detail.map(str::to_owned)))
    }

    #[test]
    fn a_session_from_start_to_end() {
        let mut store = AgentStore::default();
        store.apply(AgentEvent { app: Some("WindowsTerminal.exe".into()), ..event(State(Working), Some("Pedido"), "a") }, 0.0);
        store.apply(event(State(Working), Some("Bash: ls"), "a"), 5.0);
        let first = store.sorted()[0].clone();
        assert_eq!((first.id.as_str(), first.project.as_str(), first.since, first.updated), ("claude:a", "loja", 0.0, 5.0));
        store.apply(event(State(Done), None, "a"), 9.0);
        let done = store.sorted()[0].clone();
        assert_eq!((done.detail.as_deref(), done.since), (Some("Bash: ls"), 9.0));
        assert_eq!(done.app.as_deref(), Some("WindowsTerminal.exe"));
        store.apply(event(State(Waiting), None, "a"), 10.0);
        assert_eq!(store.sorted()[0].detail, None);
        assert!(store.apply(event(End, None, "a"), 11.0));
        assert!(!store.apply(event(End, None, "a"), 12.0));
        assert!(!store.apply(event(Touch, None, "a"), 12.0));
    }

    #[test]
    fn forgets_quiet_sessions_and_sorts_the_rest() {
        const MINUTE: Millis = 60_000.0;
        let mut store = AgentStore::default();
        for (state, id) in [(Done, "d"), (Working, "w"), (Waiting, "q")] {
            store.apply(event(State(state), None, id), 0.0);
        }
        let ids = |store: &AgentStore| store.sorted().into_iter().map(|s| s.id).collect::<Vec<_>>();
        assert_eq!(ids(&store), ["claude:q", "claude:w", "claude:d"]);
        assert!(!store.expire(29.0 * MINUTE, 30));
        assert!(store.expire(31.0 * MINUTE, 30));
        assert_eq!(ids(&store), ["claude:q", "claude:w"]);
        assert!(store.expire(13.0 * 60.0 * MINUTE, 30));
        assert!(ids(&store).is_empty());
    }

    #[test]
    fn settings_have_safe_defaults() {
        let settings = AgentSettings::from_value(&json!({ "enabled": true, "port": 80 }));
        assert_eq!((settings.enabled, settings.port, settings.allow_screens), (true, 47823, false));
        assert_eq!(AgentSettings::from_value(&serde_json::to_value(&settings).unwrap()), settings);
        let token = AgentSettings::new_token();
        assert!(token.starts_with("dw_") && token.len() == 35 && token != AgentSettings::new_token());
    }
}
