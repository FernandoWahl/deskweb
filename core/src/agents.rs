//! Agentes de IA na mesa: ajustes da conexão local, eventos de cada agente e as sessões (Agents.swift).

use percent_encoding::percent_decode_str;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;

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
    /// Apelido, fixado e silenciado, por projeto.
    pub projects: Vec<Project>,
}

/// O que a pessoa escolheu para um projeto. Vale para as sessões abertas na pasta dele ou dentro dela.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct Project {
    /// A pasta, ou o nome do projeto quando a sessão não manda a pasta.
    pub path: String,
    /// Vazio: o nome da pasta.
    pub alias: String,
    pub pinned: bool,
    /// Fora dos widgets.
    pub muted: bool,
}

impl Project {
    fn is_chosen(&self) -> bool {
        !self.alias.is_empty() || self.pinned || self.muted
    }

    /// O projeto da sessão; com um dentro do outro, o de dentro.
    fn of<'a>(session: &AgentSession, all: &'a [Self]) -> Option<&'a Self> {
        let holds = |p: &&Self| session.place().strip_prefix(&p.path).is_some_and(|rest| rest.is_empty() || rest.starts_with(['/', '\\']));
        all.iter().filter(holds).max_by_key(|p| p.path.len())
    }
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
            // Sem escolha nenhuma, o projeto sai da lista.
            projects: value["projects"].as_array().into_iter().flatten().filter_map(|p| Project::deserialize(p).ok()).filter(Project::is_chosen).collect(),
        }
    }

    pub fn edit_project(&mut self, session: &AgentSession, edit: impl FnOnce(&mut Project)) {
        let found = Project::of(session, &self.projects).cloned();
        let mut project = found.unwrap_or_else(|| Project { path: session.place().to_owned(), ..Project::default() });
        self.projects.retain(|p| p.path != project.path);
        edit(&mut project);
        project.alias = project.alias.trim().chars().take(40).collect();
        self.projects.extend(Some(project).filter(Project::is_chosen));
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

/// O andamento da lista de tarefas de uma sessão.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Tasks {
    pub done: usize,
    pub total: usize,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct AgentSession {
    /// "<fonte>:<id da sessão>"
    pub id: String,
    pub source: String,
    /// Nome da pasta do projeto; em `board`, o apelido, se houver.
    pub project: String,
    pub cwd: Option<String>,
    pub state: AgentState,
    pub detail: Option<String>,
    /// Desde quando está no estado atual.
    pub since: Millis,
    pub updated: Millis,
    /// Programa em que o agente roda ("WindowsTerminal.exe").
    pub app: Option<String>,
    /// Silenciada: fora dos widgets. Em `board`, também quando o projeto está silenciado.
    #[serde(default)]
    pub muted: bool,
    /// Estes só vêm de `board`. `folder` é o nome da pasta, quando há apelido.
    #[serde(skip_deserializing, skip_serializing_if = "Option::is_none")]
    pub folder: Option<String>,
    #[serde(skip_deserializing)]
    pub pinned: bool,
    #[serde(skip_deserializing)]
    pub subagents: usize,
    #[serde(skip_deserializing, skip_serializing_if = "Option::is_none")]
    pub tasks: Option<Tasks>,
}

impl AgentSession {
    fn place(&self) -> &str {
        self.cwd.as_deref().unwrap_or(&self.project)
    }
}

/// O que mudou nos subagentes ou na lista de tarefas da sessão.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Activity {
    AgentStarted(String),
    /// Um subagente usou uma ferramenta: continua vivo.
    AgentSeen(String),
    AgentStopped(String),
    /// Concluída ou não; tarefa nova entra na lista.
    Task(String, bool),
    TaskRemoved(String),
    /// A lista inteira, de uma vez.
    Tasks(Vec<bool>),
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
    pub activity: Option<Activity>,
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
            Some("gemini") => gemini(&json),
            Some("copilot") => copilot(&json),
            _ => native(&json),
        }
    }

    fn new(source: &str, session: String, cwd: Option<String>, (change, detail): (Change, Option<String>)) -> Self {
        let detail = detail.map(|d| clip(&d));
        Self { source: source.into(), session, cwd, project: None, change, detail, app: None, activity: None }
    }
}

use AgentState::{Done, Error, Idle, Waiting, Working};
use Change::{End, State, Touch};

/// Hooks do Claude Code: o JSON que o hook recebe, sem mudar nada.
fn claude(json: &Value) -> Result<AgentEvent, EventError> {
    let session = text(json, &["session_id"]).ok_or(EventError::Missing("session_id"))?;
    let name = text(json, &["hook_event_name"]).ok_or(EventError::Missing("hook_event_name"))?;
    let subagent = || text(json, &["agent_id"]);
    let activity = match name.as_str() {
        "PreToolUse" => subagent().map(Activity::AgentSeen).or_else(|| tasks(json)),
        "SubagentStart" => subagent().map(Activity::AgentStarted),
        "SubagentStop" => subagent().map(Activity::AgentStopped),
        "TaskCreated" | "TaskCompleted" => text(json, &["task_id"]).map(|id| Activity::Task(id, name == "TaskCompleted")),
        _ => None,
    };
    let what = match name.as_str() {
        "SessionStart" => (State(Idle), None),
        "UserPromptSubmit" => (State(Working), text(json, &["prompt"])),
        "PreToolUse" => (State(Working), describe_tool(text(json, &["tool_name"]), &json["tool_input"])),
        "PostToolUse" | "SubagentStart" | "SubagentStop" | "TaskCreated" | "TaskCompleted" | "PreCompact" => (Touch, None),
        "Notification" => (State(Waiting), text(json, &["message"])),
        "Stop" => (State(Done), None),
        "StopFailure" => (State(Error), text(json, &["error", "message"])),
        "SessionEnd" => (End, None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent { activity, ..AgentEvent::new("claude", session, text(json, &["cwd"]), what) })
}

/// O que as ferramentas de tarefas do Claude Code mudam sem avisar por um evento próprio.
fn tasks(json: &Value) -> Option<Activity> {
    let input = &json["tool_input"];
    match json["tool_name"].as_str()? {
        "TodoWrite" => Some(Activity::Tasks(input["todos"].as_array()?.iter().map(|t| t["status"] == "completed").collect())),
        "TaskUpdate" => match (text(input, &["taskId"])?, input["status"].as_str()?) {
            (id, "deleted") => Some(Activity::TaskRemoved(id)),
            (_, "completed") => None,
            (id, _) => Some(Activity::Task(id, false)),
        },
        _ => None,
    }
}

/// Hooks do Gemini CLI.
fn gemini(json: &Value) -> Result<AgentEvent, EventError> {
    let session = text(json, &["session_id"]).ok_or(EventError::Missing("session_id"))?;
    let name = text(json, &["hook_event_name"]).ok_or(EventError::Missing("hook_event_name"))?;
    let what = match name.as_str() {
        "SessionStart" => (State(Idle), None),
        "BeforeAgent" => (State(Working), text(json, &["prompt"])),
        "BeforeTool" => (State(Working), describe_tool(text(json, &["tool_name"]), &json["tool_input"])),
        "Notification" => (State(Waiting), text(json, &["message"])),
        "AfterAgent" => (State(Done), None),
        "SessionEnd" => (End, None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent::new("gemini", session, text(json, &["cwd"]), what))
}

/// Hooks do Copilot CLI, com os nomes de evento do VS Code. `notification` só existe no formato próprio dele.
fn copilot(json: &Value) -> Result<AgentEvent, EventError> {
    let session = text(json, &["session_id", "sessionId"]).ok_or(EventError::Missing("session_id"))?;
    let name = text(json, &["hook_event_name"]).ok_or(EventError::Missing("hook_event_name"))?;
    let what = match name.as_str() {
        "SessionStart" => (State(Idle), None),
        "UserPromptSubmit" => (State(Working), text(json, &["prompt"])),
        "PreToolUse" => (State(Working), describe_tool(text(json, &["tool_name"]), &json["tool_input"])),
        // Os outros tipos contam que algo em segundo plano acabou.
        "Notification" if json["notification_type"] == "permission_prompt" || json["notification_type"] == "elicitation_dialog" => {
            (State(Waiting), text(json, &["message"]))
        }
        "ErrorOccurred" if json["recoverable"] != true => (State(Error), text(&json["error"], &["message"])),
        "Notification" | "ErrorOccurred" => (Touch, None),
        "Stop" => (State(Done), None),
        "SessionEnd" => (End, None),
        _ => return Err(EventError::Unknown(name)),
    };
    Ok(AgentEvent::new("copilot", session, text(json, &["cwd"]), what))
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
    #[serde(default)]
    activity: HashMap<String, Doing>,
}

/// Subagentes rodando (com a hora do último sinal) e tarefas de uma sessão.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
struct Doing {
    agents: HashMap<String, Millis>,
    tasks: HashMap<String, bool>,
}

impl Doing {
    fn apply(&mut self, change: Activity, now: Millis) {
        match change {
            Activity::AgentStarted(id) | Activity::AgentSeen(id) => _ = self.agents.insert(id, now),
            Activity::AgentStopped(id) => _ = self.agents.remove(&id),
            Activity::Task(id, done) => {
                // Uma tarefa nova com tudo pronto começa outra lista.
                if !self.tasks.contains_key(&id) && self.tasks.values().all(|done| *done) {
                    self.tasks.clear();
                }
                self.tasks.insert(id, done);
            }
            Activity::TaskRemoved(id) => _ = self.tasks.remove(&id),
            Activity::Tasks(list) => self.tasks = list.into_iter().enumerate().map(|(i, done)| (i.to_string(), done)).collect(),
        }
    }
}

impl AgentStore {
    /// Devolve se algo mudou.
    pub fn apply(&mut self, mut event: AgentEvent, now: Millis) -> bool {
        let id = format!("{}:{}", event.source, event.session);
        let index = self.sessions.iter().position(|s| s.id == id);
        // Um subagente em segundo plano não reabre a vez que já terminou.
        if matches!(event.activity, Some(Activity::AgentSeen(_))) && index.is_some_and(|i| self.sessions[i].state == Done) {
            event.change = Touch;
        }
        if let Some(step) = event.activity.take().filter(|_| index.is_some() || event.change != Touch) {
            self.activity.entry(id.clone()).or_default().apply(step, now);
        }
        let state = match (event.change, index) {
            (State(state), _) => state,
            (End, Some(index)) => {
                self.sessions.remove(index);
                self.activity.remove(&id);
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
            self.sessions.push(AgentSession { id, source, project, cwd, state, detail, since: now, updated: now, app, muted: false, folder: None, pinned: false, subagents: 0, tasks: None });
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
    /// Os subagentes calados há 15 minutos saem da conta: um interrompido não avisa que parou.
    pub fn expire(&mut self, now: Millis, minutes: u32) -> bool {
        const ABANDONED: Millis = 12.0 * 3_600_000.0;
        const AGENT_SILENCE: Millis = 15.0 * 60_000.0;
        let before = self.clone();
        self.sessions.retain(|session| {
            let quiet = now - session.updated;
            let finished = matches!(session.state, Done | Idle | Error);
            quiet <= ABANDONED && !(finished && quiet > f64::from(minutes) * 60_000.0)
        });
        self.activity.retain(|id, doing| {
            doing.agents.retain(|_, seen| now - *seen <= AGENT_SILENCE);
            self.sessions.iter().any(|s| s.id == *id)
        });
        *self != before
    }

    pub fn sessions(&self) -> &[AgentSession] {
        &self.sessions
    }

    /// Devolve se havia essa sessão.
    pub fn set_muted(&mut self, id: &str, muted: bool) -> bool {
        let session = self.sessions.iter_mut().find(|s| s.id == id);
        session.map(|s| s.muted = muted).is_some()
    }

    /// As sessões para mostrar, com o apelido, os subagentes e as tarefas. Quem espera a pessoa vem primeiro, depois os
    /// projetos fixados e o resto; no mesmo lugar, os mais recentes.
    pub fn board(&self, projects: &[Project]) -> Vec<AgentSession> {
        let mut sessions = self.sessions.clone();
        for session in &mut sessions {
            if let Some(project) = Project::of(session, projects) {
                (session.pinned, session.muted) = (project.pinned, session.muted || project.muted);
                if !project.alias.is_empty() {
                    session.folder = Some(std::mem::replace(&mut session.project, project.alias.clone()));
                }
            }
            let Some(doing) = self.activity.get(&session.id) else { continue };
            session.subagents = doing.agents.len();
            let done = doing.tasks.values().filter(|done| **done).count();
            session.tasks = (!doing.tasks.is_empty()).then_some(Tasks { done, total: doing.tasks.len() });
        }
        sessions.sort_by(|a, b| {
            let rank = |s: &AgentSession| (s.state != Waiting, !s.pinned && s.state != Waiting, s.state);
            rank(a).cmp(&rank(b)).then(b.since.total_cmp(&a.since))
        });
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
        let first = store.board(&[])[0].clone();
        assert_eq!((first.id.as_str(), first.project.as_str(), first.since, first.updated), ("claude:a", "loja", 0.0, 5.0));
        store.apply(event(State(Done), None, "a"), 9.0);
        let done = store.board(&[])[0].clone();
        assert_eq!((done.detail.as_deref(), done.since), (Some("Bash: ls"), 9.0));
        assert_eq!(done.app.as_deref(), Some("WindowsTerminal.exe"));
        store.apply(event(State(Waiting), None, "a"), 10.0);
        assert_eq!(store.board(&[])[0].detail, None);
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
        let ids = |store: &AgentStore| store.board(&[]).into_iter().map(|s| s.id).collect::<Vec<_>>();
        assert_eq!(ids(&store), ["claude:q", "claude:w", "claude:d"]);
        assert!(!store.expire(29.0 * MINUTE, 30));
        assert!(store.expire(31.0 * MINUTE, 30));
        assert_eq!(ids(&store), ["claude:q", "claude:w"]);
        assert!(store.expire(13.0 * 60.0 * MINUTE, 30));
        assert!(ids(&store).is_empty());
    }

    #[test]
    fn counts_subagents_and_tasks() {
        let mut store = AgentStore::default();
        let mut hook = |name: &str, extra: Value, now: Millis| {
            let body = with(json!({ "session_id": "a", "cwd": "/p/x", "hook_event_name": name }), extra);
            store.apply(parse(body, Some("claude")).unwrap(), now);
            store.board(&[]).first().map(|s| (s.state, s.subagents, s.tasks.map(|t| (t.done, t.total))))
        };
        assert_eq!(hook("SubagentStart", json!({ "agent_id": "s0" }), 0.0), None, "sessão desconhecida não nasce de um subagente");
        assert_eq!(hook("UserPromptSubmit", json!({ "prompt": "Vai" }), 0.0), Some((Working, 0, None)));
        hook("SubagentStart", json!({ "agent_id": "s1" }), 0.0);
        assert_eq!(hook("SubagentStart", json!({ "agent_id": "s2" }), 0.0), Some((Working, 2, None)));
        hook("SubagentStop", json!({ "agent_id": "s1" }), 0.0);
        hook("Stop", json!({}), 0.0);
        let seen = hook("PreToolUse", json!({ "agent_id": "s2", "tool_name": "Read" }), 60_000.0);
        assert_eq!(seen, Some((Done, 1, None)), "subagente em segundo plano não reabre a vez");
        hook("TaskCreated", json!({ "task_id": "1" }), 60_000.0);
        hook("TaskCreated", json!({ "task_id": "2" }), 60_000.0);
        assert_eq!(hook("TaskCompleted", json!({ "task_id": "1" }), 60_000.0), Some((Done, 1, Some((1, 2)))));
        let update = |status: &str| json!({ "tool_name": "TaskUpdate", "tool_input": { "taskId": "2", "status": status } });
        assert_eq!(hook("PreToolUse", update("deleted"), 60_000.0), Some((Working, 1, Some((1, 1)))));
        assert_eq!(hook("TaskCreated", json!({ "task_id": "3" }), 60_000.0), Some((Working, 1, Some((0, 1)))), "tudo pronto: outra lista");
        let todos = json!({ "tool_name": "TodoWrite", "tool_input": { "todos": [{ "status": "completed" }, { "status": "pending" }] } });
        assert_eq!(hook("PreToolUse", todos, 60_000.0), Some((Working, 1, Some((1, 2)))));
        let copy: AgentStore = serde_json::from_value(serde_json::to_value(&store).unwrap()).unwrap();
        assert_eq!(copy, store);
        assert!(store.expire(17.0 * 60_000.0, 30), "calado há 15 min: foi interrompido");
        assert_eq!(store.board(&[])[0].subagents, 0);
        assert!(serde_json::from_value::<AgentStore>(json!({ "sessions": [] })).is_ok(), "arquivo da versão anterior");
    }

    #[test]
    fn alias_pin_and_mute() {
        let mut store = AgentStore::default();
        for (id, cwd, state) in [("a", "C:\\c\\api", Working), ("b", "C:\\c\\site\\web", Done), ("c", "C:\\c\\site-novo", Waiting)] {
            store.apply(AgentEvent { cwd: Some(cwd.into()), ..event(State(state), None, id) }, 0.0);
        }
        let mut settings = AgentSettings::from_value(&Value::Null);
        let web = store.sessions()[1].clone();
        settings.edit_project(&web, |p| (p.alias, p.pinned) = (" Loja ".into(), true));
        let board = store.board(&settings.projects);
        assert_eq!(board.iter().map(|s| s.project.as_str()).collect::<Vec<_>>(), ["site-novo", "Loja", "api"]);
        assert_eq!(board[1].folder.as_deref(), Some("web"));
        settings.edit_project(&web, |p| p.muted = true);
        assert!(store.set_muted("claude:a", true) && !store.set_muted("claude:x", true));
        assert_eq!(store.board(&settings.projects).iter().filter(|s| s.muted).count(), 2);
        assert_eq!(AgentSettings::from_value(&serde_json::to_value(&settings).unwrap()), settings);
        settings.edit_project(&web, |p| (p.alias, p.pinned, p.muted) = (String::new(), false, false));
        assert!(settings.projects.is_empty(), "sem escolha nenhuma, sai da lista");
        let named = |path: &str, alias: &str| Project { path: path.into(), alias: alias.into(), ..Project::default() };
        let nested = store.board(&[named("C:\\c\\site", "Fora"), named("C:\\c\\site\\web", "Dentro")]);
        assert_eq!(nested.iter().filter_map(|s| s.folder.as_ref().map(|_| s.project.as_str())).collect::<Vec<_>>(), ["Dentro"]);
    }

    #[test]
    fn gemini_and_copilot() {
        let read = |source: &str, extra: Value| parse(with(json!({ "session_id": "s", "cwd": "/p/x" }), extra), Some(source));
        let gemini = |extra| read("gemini", extra).unwrap();
        assert_eq!(gemini(json!({ "hook_event_name": "BeforeAgent", "prompt": "Oi" })).detail.as_deref(), Some("Oi"));
        assert_eq!(gemini(json!({ "hook_event_name": "Notification", "message": "Posso?" })).change, State(Waiting));
        assert_eq!(gemini(json!({ "hook_event_name": "AfterAgent" })).change, State(Done));
        assert!(read("gemini", json!({ "hook_event_name": "AfterModel" })).is_err());
        let copilot = |extra| read("copilot", extra).unwrap();
        let notice = |kind: &str| copilot(json!({ "hook_event_name": "Notification", "notification_type": kind })).change;
        assert_eq!((notice("permission_prompt"), notice("agent_idle")), (State(Waiting), Touch));
        let failed = |recoverable: bool| copilot(json!({ "hook_event_name": "ErrorOccurred", "error": { "message": "Caiu" }, "recoverable": recoverable }));
        assert_eq!((failed(false).change, failed(false).detail.as_deref(), failed(true).change), (State(Error), Some("Caiu"), Touch));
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
