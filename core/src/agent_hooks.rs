//! Avisos dos agentes de código: o que entra no arquivo de ajustes de cada um (AgentIntegrations.swift) e o que o próprio
//! `deskweb-hook.exe` faz quando um deles o chama.

use crate::settings::write_atomically;
use serde_json::{Map, Value, json};
use std::io::{self, Read, Write};
use std::net::{Ipv4Addr, SocketAddr, TcpStream};
use std::path::Path;
use std::sync::mpsc::{RecvTimeoutError, channel};
use std::time::{Duration, Instant};

/// Nome do programa que os agentes chamam; também identifica os hooks do DeskWeb.
pub const MARKER: &str = "deskweb-hook";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Agent {
    Claude,
    Codex,
    Cursor,
    Antigravity,
    Gemini,
    Copilot,
    OpenCode,
}

/// Situação dos hooks de um agente.
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize)]
#[serde(rename_all = "lowercase")]
pub enum HookState {
    Off,
    /// Conectado por uma versão antiga: faltam eventos.
    Outdated,
    Connected,
}

impl Agent {
    pub const ALL: [Self; 7] = [Self::Claude, Self::Codex, Self::Cursor, Self::Antigravity, Self::Gemini, Self::Copilot, Self::OpenCode];

    /// Nome na conexão local e na linha de comando.
    pub fn id(self) -> &'static str {
        match self {
            Self::Claude => "claude",
            Self::Codex => "codex",
            Self::Cursor => "cursor",
            Self::Antigravity => "agy",
            Self::Gemini => "gemini",
            Self::Copilot => "copilot",
            Self::OpenCode => "opencode",
        }
    }

    pub fn from_id(id: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|a| a.id() == id)
    }

    /// Arquivo de ajustes dele, a partir da pasta da pessoa.
    pub fn file(self) -> &'static str {
        match self {
            Self::Claude => ".claude/settings.json",
            Self::Codex => ".codex/config.toml",
            Self::Cursor => ".cursor/hooks.json",
            Self::Antigravity => ".gemini/config/hooks.json",
            Self::Gemini => ".gemini/settings.json",
            Self::Copilot => ".copilot/hooks/deskweb.json",
            Self::OpenCode => ".config/opencode/plugins/deskweb.js",
        }
    }

    /// O arquivo é só do DeskWeb: remover é apagar.
    fn owns_file(self) -> bool {
        matches!(self, Self::Copilot | Self::OpenCode)
    }

    fn events(self) -> &'static [&'static str] {
        match self {
            Self::Claude => &[
                "SessionStart", "UserPromptSubmit", "PreToolUse", "Notification", "SubagentStart", "SubagentStop", "TaskCreated",
                "TaskCompleted", "Stop", "SessionEnd",
            ],
            Self::Codex | Self::OpenCode => &[],
            Self::Cursor => &["sessionStart", "beforeSubmitPrompt", "preToolUse", "postToolUse", "stop", "sessionEnd"],
            Self::Antigravity => &["PreInvocation", "PreToolUse", "PostToolUse", "PostInvocation", "Stop"],
            Self::Gemini => &["SessionStart", "BeforeAgent", "BeforeTool", "Notification", "AfterAgent", "SessionEnd"],
            // Com estes nomes o JSON vem quase igual ao do Claude Code; `notification` só existe no formato próprio dele.
            Self::Copilot => &["SessionStart", "UserPromptSubmit", "PreToolUse", "notification", "Stop", "ErrorOccurred", "SessionEnd"],
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum HookError {
    /// O arquivo não é o que o agente grava.
    Unreadable,
    /// O Codex já avisa outro programa: mexer quebraria o que a pessoa usa.
    Conflict(String),
    Io(String),
}

/// Muda o arquivo do agente na pasta da pessoa, com uma cópia do anterior ao lado (`.deskweb-backup`).
fn change_file(agent: Agent, home: &Path, edit: impl FnOnce(&str) -> Result<String, HookError>) -> Result<(), HookError> {
    let failed = |error: io::Error| HookError::Io(error.to_string());
    let path = home.join(agent.file());
    let current = match std::fs::read_to_string(&path) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => String::new(),
        other => other.map_err(failed)?,
    };
    let next = edit(&current)?;
    if next == current {
        return Ok(());
    }
    if !current.is_empty() && !agent.owns_file() {
        let mut backup = path.clone().into_os_string();
        backup.push(".deskweb-backup");
        std::fs::write(backup, &current).map_err(failed)?;
    }
    write_atomically(&path, next.as_bytes()).map_err(failed)
}

pub fn install_in(agent: Agent, home: &Path, program: &str) -> Result<(), HookError> {
    change_file(agent, home, |current| install(agent, current, program))
}

pub fn remove_from(agent: Agent, home: &Path) -> Result<(), HookError> {
    if state_in(agent, home) == HookState::Off {
        return Ok(());
    }
    if agent.owns_file() {
        return std::fs::remove_file(home.join(agent.file())).map_err(|error| HookError::Io(error.to_string()));
    }
    change_file(agent, home, |current| remove(agent, current))
}

pub fn state_in(agent: Agent, home: &Path) -> HookState {
    std::fs::read_to_string(home.join(agent.file())).map_or(HookState::Off, |text| state(agent, &text))
}

/// O arquivo com os hooks do DeskWeb no lugar dos que já existiam. O resto fica como estava.
/// `program` precisa valer sem aspas em bash, cmd e PowerShell: cada agente usa um. No OpenCode, que não chama programa
/// nenhum, é o arquivo com a porta e o token.
fn install(agent: Agent, current: &str, program: &str) -> Result<String, HookError> {
    match agent {
        Agent::Codex => return install_codex(current, program),
        Agent::OpenCode => return Ok(include_str!("opencode-plugin.js").replace("\"__CONNECTION__\"", &json!(program).to_string())),
        Agent::Copilot => {
            let hook = json!([{ "type": "command", "exec": program, "args": ["copilot"], "timeoutSec": 5 }]);
            let hooks: Map<String, Value> = agent.events().iter().map(|event| (event.to_string(), hook.clone())).collect();
            return Ok(format!("{:#}\n", json!({ "version": 1, "hooks": hooks })));
        }
        _ => {}
    }
    let mut config = parse(&remove(agent, current)?)?;
    if agent == Agent::Antigravity {
        let hooks: Map<String, Value> = agent.events().iter().map(|event| {
            let hook = json!({ "type": "command", "command": format!("{program} agy {event}"), "timeout": 10 });
            let is_tool = event.ends_with("ToolUse");
            (event.to_string(), json!([if is_tool { json!({ "matcher": "*", "hooks": [hook] }) } else { hook }]))
        }).collect();
        config.insert("deskweb".into(), hooks.into());
        return Ok(pretty(config));
    }
    let hooks = config.entry("hooks").or_insert_with(|| json!({})).as_object_mut().ok_or(HookError::Unreadable)?;
    for event in agent.events() {
        let hook = if agent == Agent::Claude {
            let command = json!({ "type": "command", "command": format!("{program} claude"), "timeout": 5 });
            let mut group = json!({ "hooks": [command] });
            if *event == "PreToolUse" {
                group["matcher"] = "*".into();
            }
            group
        } else if agent == Agent::Gemini {
            // Sem `matcher`, vale para tudo: aqui ele é uma expressão regular. O tempo é em milissegundos.
            json!({ "hooks": [{ "type": "command", "command": format!("{program} gemini"), "timeout": 5000 }] })
        } else {
            json!({ "command": format!("{program} cursor {event}"), "timeout": 5 })
        };
        hooks.entry(*event).or_insert_with(|| json!([])).as_array_mut().ok_or(HookError::Unreadable)?.push(hook);
    }
    if agent == Agent::Cursor {
        config.entry("version").or_insert(json!(1));
    }
    Ok(pretty(config))
}

/// Tira só os do DeskWeb. O que ficar vazio sai junto.
fn remove(agent: Agent, current: &str) -> Result<String, HookError> {
    let mut config = match agent {
        Agent::Codex => return Ok(remove_codex(current)),
        _ => parse(current)?,
    };
    if agent == Agent::Antigravity {
        config.remove("deskweb");
        return Ok(pretty(config));
    }
    if let Some(hooks) = config.get_mut("hooks").and_then(Value::as_object_mut) {
        hooks.retain(|_, list| {
            let Some(list) = list.as_array_mut() else { return true };
            list.retain_mut(|entry| match entry.get_mut("hooks").and_then(Value::as_array_mut) {
                Some(group) => {
                    group.retain(|hook| !is_ours(hook));
                    !group.is_empty()
                }
                None => !is_ours(entry),
            });
            !list.is_empty()
        });
        if hooks.is_empty() && agent != Agent::Cursor {
            config.remove("hooks");
        }
    }
    Ok(pretty(config))
}

fn state(agent: Agent, current: &str) -> HookState {
    let found: Vec<bool> = match agent {
        Agent::Codex => vec![current.lines().any(|line| is_notify(line) && line.contains(MARKER))],
        Agent::Copilot | Agent::OpenCode => vec![current.contains(MARKER)],
        _ => {
            let config = Value::from(parse(current).unwrap_or_default());
            let hooks = &config[if agent == Agent::Antigravity { "deskweb" } else { "hooks" }];
            agent.events().iter().map(|event| hooks[*event].to_string().contains(MARKER)).collect()
        }
    };
    match (found.contains(&true), found.contains(&false)) {
        (false, _) => HookState::Off,
        (true, true) => HookState::Outdated,
        (true, false) => HookState::Connected,
    }
}

fn is_ours(hook: &Value) -> bool {
    hook["command"].as_str().is_some_and(|c| c.contains(MARKER))
}

fn parse(text: &str) -> Result<Map<String, Value>, HookError> {
    // O Bloco de Notas e o PowerShell gravam esta marca no começo.
    let text = text.trim_start_matches('\u{feff}').trim();
    if text.is_empty() {
        return Ok(Map::new());
    }
    serde_json::from_str(text).map_err(|_| HookError::Unreadable)
}

fn pretty(config: Map<String, Value>) -> String {
    format!("{:#}\n", Value::from(config))
}

const CODEX_NOTE: &str = "# DeskWeb: avisa a mesa quando o Codex termina a vez";

fn is_notify(line: &str) -> bool {
    line.trim().strip_prefix("notify").is_some_and(|rest| rest.trim_start().starts_with('='))
}

/// `notify` é chave do topo do TOML: entra antes da primeira tabela.
fn install_codex(current: &str, program: &str) -> Result<String, HookError> {
    let current = remove_codex(current);
    let mut lines: Vec<&str> = current.lines().collect();
    let table = lines.iter().position(|l| l.trim().starts_with('[')).unwrap_or(lines.len());
    if let Some(other) = lines[..table].iter().find(|l| is_notify(l)) {
        return Err(HookError::Conflict(other.trim().into()));
    }
    // O texto do JSON também é um texto válido no TOML.
    let notify = format!("notify = {}", json!([program, "codex"]));
    let mut end = table;
    while end > 0 && lines[end - 1].trim().is_empty() {
        end -= 1;
    }
    let mut block = vec![CODEX_NOTE, &notify];
    if end > 0 {
        block.insert(0, "");
    }
    lines.splice(end..end, block);
    Ok(lines.join("\n") + "\n")
}

fn remove_codex(current: &str) -> String {
    let kept: Vec<&str> = current.lines().filter(|l| *l != CODEX_NOTE && !(is_notify(l) && l.contains(MARKER))).collect();
    if kept.is_empty() { String::new() } else { kept.join("\n") + "\n" }
}

/// Na pasta de ajustes do app.
pub const CONNECTION_FILE: &str = "agent-connection.json";

/// Porta e token, para o hook.
pub fn connection(port: u16, token: &str) -> String {
    json!({ "port": port, "token": token }).to_string()
}

/// A resposta neutra: estes leem a saída e só seguem com ela.
fn reply(agent: Agent, event: &str) -> &'static str {
    match (agent, event) {
        (Agent::Cursor, "beforeSubmitPrompt") => "{\"continue\":true}\n",
        (Agent::Antigravity, "Stop") => "{\"decision\":\"\"}\n",
        (Agent::Antigravity, "PreToolUse") | (Agent::Claude | Agent::Codex | Agent::OpenCode, _) => "",
        (Agent::Cursor | Agent::Antigravity | Agent::Gemini | Agent::Copilot, _) => "{}\n",
    }
}

/// A linha de comando traz o agente, e o evento ou (Codex) o JSON.
/// Nunca falha: o agente não pode travar nem dar erro por causa da mesa.
pub fn run(args: &[String], input: impl Read + Send + 'static, mut output: impl Write, connection: &str, app: Option<&str>) {
    let Some(agent) = args.first().and_then(|id| Agent::from_id(id)) else { return };
    let extra = args.get(1).map(String::as_str).unwrap_or_default();
    let event = if extra.bytes().all(|b| b.is_ascii_alphabetic()) { extra } else { "" };
    let _ = output.write_all(reply(agent, event).as_bytes()).and_then(|()| output.flush());
    let body = if agent == Agent::Codex { extra.as_bytes().to_vec() } else { read_json(input) };
    let connection: Value = serde_json::from_str(connection).unwrap_or_default();
    if let (Some(port), Some(token), false) = (connection["port"].as_u64(), connection["token"].as_str(), body.is_empty()) {
        let cwd = std::env::current_dir().map(|d| d.display().to_string()).unwrap_or_default();
        let clean = |text: &str| text.replace(['\r', '\n'], "");
        let head = format!(
            "POST /v1/agents/events?source={}&event={event} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nAuthorization: Bearer {}\r\n\
             X-DeskWeb-Cwd: {}\r\nX-DeskWeb-App: {}\r\nContent-Length: {}\r\n\r\n",
            agent.id(),
            clean(token),
            clean(&cwd),
            clean(app.unwrap_or_default()),
            body.len(),
        );
        // Sem o DeskWeb ouvindo não há o que fazer.
        let _ = send(port as u16, &[head.as_bytes(), &body].concat());
    }
}

/// O agente pode deixar a entrada aberta depois do JSON: lê até ela fechar, até o JSON ficar completo, ou por 3 s.
fn read_json(mut input: impl Read + Send + 'static) -> Vec<u8> {
    let deadline = Instant::now() + Duration::from_secs(3);
    let (sender, receiver) = channel();
    std::thread::spawn(move || {
        let mut chunk = [0; 16 * 1024];
        while let Ok(read @ 1..) = input.read(&mut chunk) {
            if sender.send(chunk[..read].to_vec()).is_err() {
                return;
            }
        }
    });
    let mut data = Vec::new();
    loop {
        match receiver.recv_timeout(deadline.saturating_duration_since(Instant::now())) {
            Ok(chunk) => data.extend(chunk),
            Err(RecvTimeoutError::Timeout | RecvTimeoutError::Disconnected) => return data,
        }
        if data.trim_ascii_end().ends_with(b"}") && serde_json::from_slice::<Value>(&data).is_ok() {
            return data;
        }
    }
}

fn send(port: u16, request: &[u8]) -> io::Result<()> {
    let mut stream = TcpStream::connect_timeout(&SocketAddr::from((Ipv4Addr::LOCALHOST, port)), Duration::from_secs(1))?;
    stream.set_write_timeout(Some(Duration::from_secs(3)))?;
    stream.set_read_timeout(Some(Duration::from_secs(3)))?;
    stream.write_all(request)?;
    stream.read_to_end(&mut Vec::new()).map(|_| ())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::local_http::{Response, Server};
    use crate::testing::TempFolder;
    use std::sync::{Arc, Mutex};

    const PROGRAM: &str = "C:/Users/JOAOSI~1/deskweb-hook.exe";

    fn json_of(text: &str) -> Value {
        serde_json::from_str(text).unwrap()
    }

    #[test]
    fn keeps_what_the_person_had_and_never_duplicates() {
        let cases = [
            (Agent::Claude, json!({ "model": "opus", "hooks": { "Stop": [{ "hooks": [{ "type": "command", "command": "say" }] }] } })),
            (Agent::Cursor, json!({ "version": 1, "hooks": { "stop": [{ "command": "outro.sh" }], "afterFileEdit": [{ "command": "fmt" }] } })),
            (Agent::Gemini, json!({ "theme": "x" })),
            (Agent::Antigravity, json!({ "orca-status": { "Stop": [{ "command": "orca.sh" }] } })),
        ];
        for (agent, original) in cases {
            let once = install(agent, &format!("\u{feff}{original}"), PROGRAM).unwrap();
            assert_eq!(state(agent, &once), HookState::Connected);
            assert_eq!(install(agent, &once, PROGRAM).unwrap(), once);
            let removed = remove(agent, &once).unwrap();
            assert_eq!(state(agent, &removed), HookState::Off);
            assert_eq!(json_of(&removed), original);
            assert_eq!(install(agent, "[]", PROGRAM), Err(HookError::Unreadable));
        }
    }

    #[test]
    fn commands_of_each_agent() {
        let new = |agent| json_of(&install(agent, "", PROGRAM).unwrap());
        let claude = new(Agent::Claude);
        assert_eq!(claude["hooks"]["Stop"][0]["hooks"][0]["command"], format!("{PROGRAM} claude"));
        assert_eq!(claude["hooks"]["PreToolUse"][0]["matcher"], "*");
        let cursor = new(Agent::Cursor);
        assert_eq!((&cursor["version"], &cursor["hooks"]["stop"][0]["command"]), (&json!(1), &json!(format!("{PROGRAM} cursor stop"))));
        let agy = new(Agent::Antigravity);
        assert_eq!(agy["deskweb"]["PreToolUse"][0]["hooks"][0]["command"], format!("{PROGRAM} agy PreToolUse"));
        assert_eq!(agy["deskweb"]["Stop"][0]["timeout"], 10);
    }

    #[test]
    fn old_hooks_ask_for_an_update() {
        let mut config = json_of(&install(Agent::Claude, "", PROGRAM).unwrap());
        config["hooks"].as_object_mut().unwrap().remove("SubagentStart");
        assert_eq!(state(Agent::Claude, &config.to_string()), HookState::Outdated);
    }

    #[test]
    fn files_only_ours_come_and_go() {
        let home = TempFolder::new();
        for agent in [Agent::Copilot, Agent::OpenCode] {
            let file = home.path().join(agent.file());
            install_in(agent, home.path(), "C:\\eu\\deskweb-hook.exe").unwrap();
            assert!(std::fs::read_to_string(&file).unwrap().contains("C:\\\\eu"), "o caminho vai com as barras escapadas");
            assert_eq!(state_in(agent, home.path()), HookState::Connected);
            install_in(agent, home.path(), PROGRAM).unwrap();
            remove_from(agent, home.path()).unwrap();
            assert_eq!(std::fs::read_dir(file.parent().unwrap()).unwrap().count(), 0, "nem cópia fica");
        }
    }

    #[test]
    fn codex_notify_goes_before_the_first_table() {
        let toml = "model = \"gpt-5\"\n\n[profiles.rapido]\nmodel = \"mini\"\n";
        let merged = install(Agent::Codex, toml, PROGRAM).unwrap();
        let line = format!("notify = [\"{PROGRAM}\",\"codex\"]");
        assert_eq!(merged, format!("model = \"gpt-5\"\n\n{CODEX_NOTE}\n{line}\n\n[profiles.rapido]\nmodel = \"mini\"\n"));
        assert_eq!(state(Agent::Codex, &merged), HookState::Connected);
        assert_eq!(install(Agent::Codex, &merged, PROGRAM).unwrap().matches("notify =").count(), 1);
        assert_eq!(state(Agent::Codex, &remove(Agent::Codex, &merged).unwrap()), HookState::Off);
        assert_eq!(install(Agent::Codex, "", PROGRAM).unwrap(), format!("{CODEX_NOTE}\n{line}\n"));
        assert_eq!(install(Agent::Codex, "notify = [\"outro\"]\n", PROGRAM), Err(HookError::Conflict("notify = [\"outro\"]".into())));
    }

    #[test]
    fn changes_the_file_and_keeps_a_copy() {
        let home = TempFolder::new();
        let file = home.path().join(Agent::Claude.file());
        remove_from(Agent::Claude, home.path()).unwrap();
        assert!(!file.exists(), "sem hooks, não cria nada");
        install_in(Agent::Claude, home.path(), PROGRAM).unwrap();
        assert_eq!(state_in(Agent::Claude, home.path()), HookState::Connected);
        std::fs::write(&file, "{\"model\":\"opus\"}").unwrap();
        install_in(Agent::Claude, home.path(), PROGRAM).unwrap();
        assert_eq!(std::fs::read_to_string(home.path().join(".claude/settings.json.deskweb-backup")).unwrap(), "{\"model\":\"opus\"}");
        remove_from(Agent::Claude, home.path()).unwrap();
        assert_eq!(json_of(&std::fs::read_to_string(&file).unwrap()), json!({ "model": "opus" }));
        std::fs::write(&file, "{ quebrado").unwrap();
        assert_eq!(install_in(Agent::Claude, home.path(), PROGRAM), Err(HookError::Unreadable));
        assert_eq!(std::fs::read_to_string(&file).unwrap(), "{ quebrado");
    }

    /// Entrada que nunca fecha, como a do Antigravity.
    struct Open(Option<Vec<u8>>);

    impl Read for Open {
        fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
            let Some(data) = self.0.take() else { loop { std::thread::park() } };
            buffer[..data.len()].copy_from_slice(&data);
            Ok(data.len())
        }
    }

    #[test]
    fn sends_the_event_without_waiting_for_the_input_to_close() {
        let received = Arc::new(Mutex::new(Vec::new()));
        let log = Arc::clone(&received);
        let server = Server::start(0, move |request| {
            log.lock().unwrap().push(request.clone());
            Response::empty(200)
        })
        .unwrap();
        let file = connection(server.port(), "segredo");
        let call = |args: &[&str]| {
            let (args, mut output) = (args.iter().map(|a| a.to_string()).collect::<Vec<_>>(), Vec::new());
            run(&args, Open(Some(b"{\"conversation_id\":\"g1\"}\n".to_vec())), &mut output, &file, Some("Code.exe"));
            String::from_utf8(output).unwrap()
        };
        let start = Instant::now();
        assert_eq!(call(&["agy", "Stop"]), "{\"decision\":\"\"}\n");
        assert_eq!(call(&["cursor", "beforeSubmitPrompt"]), "{\"continue\":true}\n");
        assert_eq!(call(&["codex", "{\"type\":\"x\"}"]), "");
        assert_eq!(call(&["outro"]), "");
        assert!(start.elapsed() < Duration::from_secs(2));
        let received = received.lock().unwrap();
        assert_eq!(received.len(), 3);
        assert_eq!((received[0].query("source"), received[0].query("event")), (Some("agy"), Some("Stop")));
        assert_eq!((received[0].header("authorization"), received[0].header("x-deskweb-app")), (Some("Bearer segredo"), Some("Code.exe")));
        assert_eq!(received[2].body, b"{\"type\":\"x\"}");
    }

    #[test]
    fn stays_quiet_without_the_app() {
        let mut output = Vec::new();
        for connection in ["", "{\"port\":1,\"token\":\"t\"}"] {
            run(&["claude".into()], &b"{}"[..], &mut output, connection, None);
        }
        assert!(output.is_empty());
    }
}
