//! Ajustes › Agentes de IA: liga a conexão local, guarda sessões e avisos, instala os hooks e atende o MCP
//! (AgentsController.swift).

use crate::backup::Backups;
use crate::engine::{Engine, parse_url};
use crate::log::Log;
use crate::texts::t;
use crate::{gallery, native, screenshot};
use deskweb_core::agent_hooks::{self, Agent, HookError};
use deskweb_core::agents::{AgentEvent, AgentSession, AgentSettings, AgentStore, now_millis};
use deskweb_core::context::Screen;
use deskweb_core::desk_notes;
use deskweb_core::inbox::{Card, CardInput, Inbox};
use deskweb_core::local_api::{ActionResult, Desk, LocalApi, SavedWidget, WidgetChange};
use deskweb_core::local_http::Server;
use deskweb_core::profiles::ContentKind;
use deskweb_core::widget_library::Widget;
use deskweb_core::widgets::{Placement, Sizes};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::io;
use std::path::PathBuf;
use std::sync::mpsc::{RecvTimeoutError, Sender, channel};
use std::sync::{Arc, Mutex, OnceLock, Weak};
use std::time::Duration;
use tauri::{State, WebviewWindow};

/// De quanto em quanto tempo sai o que venceu.
const CLEANING: Duration = Duration::from_secs(30);
/// Junta as mudanças seguidas numa gravação só.
const SETTLE: Duration = Duration::from_secs(1);
const PHOTO: Duration = Duration::from_secs(10);

/// O que chegou. Gravado, para sobreviver ao reinício.
#[derive(Default, Serialize, Deserialize)]
struct Received {
    agents: AgentStore,
    inbox: Inbox,
}

pub struct Agents {
    engine: Arc<Engine>,
    log: Arc<Log>,
    config: PathBuf,
    home: PathBuf,
    received: Mutex<Received>,
    /// O erro é o motivo de não estar ouvindo.
    server: Mutex<Result<Option<Server>, String>>,
    changed: Sender<()>,
    /// Chega depois: o backup também precisa dos agentes.
    pub backups: OnceLock<Arc<Backups>>,
    /// A janela da página padrão de cada tela, para a foto que o agente pede.
    pub windows: Mutex<BTreeMap<String, WebviewWindow>>,
    /// Para o servidor não manter o app vivo.
    this: Weak<Self>,
}

impl Agents {
    pub fn new(engine: Arc<Engine>, log: Arc<Log>, config: PathBuf, home: PathBuf) -> Arc<Self> {
        let (changed, changes) = channel();
        let agents = Arc::new_cyclic(|this| Self {
            received: Mutex::new(read_received(&config, &log)),
            server: Mutex::new(Ok(None)),
            backups: OnceLock::new(),
            windows: Mutex::default(),
            this: this.clone(),
            engine,
            log,
            config,
            home,
            changed,
        });
        agents.expire();
        agents.apply();
        let watched = Arc::clone(&agents);
        std::thread::spawn(move || {
            loop {
                match changes.recv_timeout(CLEANING) {
                    Ok(()) => {
                        std::thread::sleep(SETTLE);
                        while changes.try_recv().is_ok() {}
                        watched.save();
                    }
                    Err(RecvTimeoutError::Timeout) => watched.expire(),
                    Err(RecvTimeoutError::Disconnected) => return,
                }
            }
        });
        agents
    }

    fn save(&self) {
        let saved = serde_json::to_vec(&*self.received.lock().unwrap()).map_err(io::Error::from);
        if let Err(error) = saved.and_then(|data| std::fs::write(state_file(&self.config), data)) {
            self.log.write(&format!("agentes: não gravou o que chegou: {error}"));
        }
    }

    fn expire(&self) {
        let minutes = self.settings().forget_after_minutes;
        self.edit(|r| r.agents.expire(now_millis(), minutes) | r.inbox.expire(now_millis()));
    }

    /// Muda o que chegou; se algo mudou, avisa as páginas e grava.
    fn edit(&self, change: impl FnOnce(&mut Received) -> bool) -> bool {
        let changed = change(&mut self.received.lock().unwrap());
        if changed {
            self.publish();
            // Só falha com o app fechando.
            let _ = self.changed.send(());
        }
        changed
    }

    /// As sessões só com a conexão local ligada; os avisos também chegam pelo ntfy, que não depende dela.
    pub fn publish(&self) {
        let connected = self.settings().enabled;
        let follows_ntfy = self.engine.with_settings(|s| s.accounts.iter().any(|a| !a.ntfy_topics().is_empty()));
        let sessions = if connected { self.sessions().into_iter().filter(|s| !s.muted).collect() } else { Vec::new() };
        let cards = if connected || follows_ntfy { self.cards() } else { Vec::new() };
        self.engine.set_board(sessions, cards);
    }

    /// Os ajustes mudaram por fora (backup restaurado).
    pub fn reload(&self) -> Result<(), String> {
        self.change(|_| {})?;
        self.apply();
        Ok(())
    }

    /// Liga, desliga ou reinicia o servidor conforme os ajustes.
    fn apply(&self) {
        let settings = self.settings();
        let file = self.config.join(agent_hooks::CONNECTION_FILE);
        let mut server = self.server.lock().unwrap();
        // Solta a porta antes de abrir de novo.
        *server = Ok(None);
        if settings.enabled {
            *server = self.start(&settings).map(Some);
            if let Err(error) = &*server {
                self.log.write(&format!("agentes: {error}"));
            }
            let connection = agent_hooks::connection(settings.port, &settings.token);
            if let Err(error) = std::fs::write(file, connection) {
                self.log.write(&format!("agentes: não gravou a conexão dos hooks: {error}"));
            }
        } else if let Err(error) = std::fs::remove_file(file)
            && error.kind() != io::ErrorKind::NotFound
        {
            self.log.write(&format!("agentes: não apagou a conexão dos hooks: {error}"));
        }
        drop(server);
        self.publish();
    }

    fn start(&self, settings: &AgentSettings) -> Result<Server, String> {
        let api = LocalApi { port: settings.port, token: settings.token.clone(), version: env!("CARGO_PKG_VERSION") };
        let desk = self.this.clone();
        let answer = move |request: &_| match desk.upgrade() {
            Some(desk) => api.answer(request, &*desk),
            None => deskweb_core::local_http::Response::error(503, "DeskWeb is not ready"),
        };
        Server::start(settings.port, answer).map_err(|error| match error.kind() {
            // O Windows também reserva faixas de portas, e aí nega a permissão.
            io::ErrorKind::AddrInUse | io::ErrorKind::PermissionDenied => {
                let language = self.engine.language();
                t(&language, "A porta {porta} já está em uso por outro programa. Escolha outra.").replace("{porta}", &settings.port.to_string())
            }
            _ => error.to_string(),
        })
    }

    fn change(&self, edit: impl FnOnce(&mut AgentSettings)) -> Result<(), String> {
        let before = self.settings();
        self.engine.change(|settings| {
            edit(&mut settings.agents);
            if settings.agents.enabled && settings.agents.token.is_empty() {
                settings.agents.token = AgentSettings::new_token();
            }
        })?;
        let after = self.settings();
        if (before.enabled, before.port, &before.token) != (after.enabled, after.port, &after.token) {
            self.apply();
        } else if before.projects != after.projects {
            self.publish();
        }
        Ok(())
    }

    /// Clique na sessão, na mesa.
    pub fn open(&self, session: &str) {
        let app = self.sessions().into_iter().find(|s| s.id == session).and_then(|s| s.app);
        app.map(|app| native::bring_to_front(&app));
    }

    pub fn answer(&self, card: &str, answer: &str) {
        self.edit(|r| r.inbox.answer(card, answer, now_millis()));
    }

    /// O que a tela mostra.
    fn view(&self) -> Value {
        let settings = self.settings();
        let hooks: Map<_, _> = Agent::ALL.iter().map(|a| (a.id().to_owned(), json!(agent_hooks::state_in(*a, &self.home)))).collect();
        let status = match &*self.server.lock().unwrap() {
            Ok(server) => json!({ "running": server.is_some() }),
            Err(error) => json!({ "running": false, "error": error }),
        };
        json!({ "settings": settings, "status": status, "hooks": hooks, "sessions": self.sessions(), "cards": self.cards() })
    }

    /// Aviso curto na mesa sobre o que um agente mudou.
    fn notice(&self, title: String, text: Option<&str>) {
        let text = text.map(str::to_owned);
        self.post_card(CardInput { title, text, source: Some("MCP".into()), ttl: Some(600.0), ..CardInput::default() });
    }

    /// Widgets postos numa tela no perfil dela.
    fn placements(&self, screen: &str) -> Vec<Placement> {
        self.engine.with_settings(|s| s.screen_widgets(s.profile_on(screen), screen).widgets)
    }

    fn describe_widget(&self, widget: &Widget) -> Value {
        let mut item = json!({ "id": widget.id, "title": widget.title(), "kind": "user" });
        match &widget.result {
            Ok(compiled) => {
                let Sizes { default, min, max } = compiled.manifest.size;
                item["size"] = json!({ "default": [default.w, default.h], "min": [min.w, min.h], "max": [max.w, max.h] });
                item["options"] = compiled.manifest.options.iter().map(|o| o["key"].clone()).collect();
            }
            Err(error) => item["error"] = self.engine.describe_error(error).into(),
        }
        item
    }

    /// Tela por id, número ou nome; sem nada, a principal. Sai com o apelido em `name`.
    fn screen(&self, wanted: Option<&str>) -> ActionResult<Screen> {
        let named = |screen: Screen| Screen { name: self.engine.title(&screen), ..screen };
        let screens: Vec<_> = self.engine.connected().into_iter().map(named).collect();
        desk_notes::find(wanted, &screens).cloned()
    }
}

fn state_file(config: &std::path::Path) -> PathBuf {
    config.join("agents-state.json")
}

fn read_received(config: &std::path::Path, log: &Log) -> Received {
    let read = std::fs::read(state_file(config)).and_then(|data| Ok(serde_json::from_slice(&data)?));
    read.unwrap_or_else(|error: io::Error| {
        if error.kind() != io::ErrorKind::NotFound {
            log.write(&format!("agentes: começa do zero, não leu o que tinha chegado: {error}"));
        }
        Received::default()
    })
}

/// O caminho do `deskweb-hook.exe` como cada agente aceita. O Codex e o Copilot abrem o programa direto; os outros passam
/// por bash, cmd ou PowerShell, e só um caminho sem espaços, com `/` e sem aspas vale nos três.
fn hook_program(agent: Agent) -> io::Result<String> {
    let name = format!("{}{}", agent_hooks::MARKER, std::env::consts::EXE_SUFFIX);
    let path = std::env::current_exe()?.with_file_name(&name);
    if matches!(agent, Agent::Codex | Agent::Copilot) {
        return Ok(path.display().to_string());
    }
    let is_plain = |path: &String| path.chars().all(|c| c.is_ascii_alphanumeric() || ":\\/._-~".contains(c));
    let folder = path.parent().map(|f| f.display().to_string()).unwrap_or_default();
    // Só a pasta: o nome curto do programa perderia a marca que identifica os hooks.
    let plain = Some(folder.clone()).filter(is_plain).or_else(|| native::short_path(&folder).filter(is_plain));
    // Sem caminho curto neste disco, com aspas ainda vale em bash e cmd.
    let command = plain.map_or_else(|| format!("\"{folder}/{name}\""), |folder| format!("{folder}/{name}"));
    Ok(command.replace('\\', "/"))
}

impl Desk for Agents {
    fn settings(&self) -> AgentSettings {
        self.engine.with_settings(|s| s.agents.clone())
    }

    fn receive(&self, event: AgentEvent) {
        self.edit(|r| r.agents.apply(event, now_millis()));
    }

    fn sessions(&self) -> Vec<AgentSession> {
        let projects = self.settings().projects; // antes de travar o que chegou
        self.received.lock().unwrap().agents.board(&projects)
    }

    fn cards(&self) -> Vec<Card> {
        self.received.lock().unwrap().inbox.sorted()
    }

    fn post_card(&self, input: CardInput) -> Card {
        let mut card = None;
        self.edit(|r| card.insert(r.inbox.upsert(input, now_millis())).updated > 0.0);
        card.expect("upsert sempre devolve o card")
    }

    fn remove_card(&self, id: &str) -> bool {
        self.edit(|r| r.inbox.remove(id))
    }

    fn clear_cards(&self) {
        self.edit(|r| r.inbox.clear());
    }

    fn describe(&self) -> Value {
        let describe = |screen: Screen| {
            let placed = |item: Placement| json!({ "instance": item.id, "widget": item.widget, "x": item.x, "y": item.y, "w": item.w, "h": item.h });
            let widgets: Vec<_> = self.placements(&screen.id).into_iter().map(placed).collect();
            let mut value = json!({ "id": screen.id, "index": screen.index, "name": self.engine.title(&screen), "profile": self.engine.with_settings(|s| s.profile_on(&screen.id).to_owned()), "widgets": widgets });
            let shows = self.engine.with_settings(|s| s.shown_on(&screen.id));
            value["shows"] = json!(shows);
            if shows == ContentKind::None {
                value["note"] = "Shows nothing from DeskWeb: widgets are not visible on this screen.".into();
            }
            match self.engine.page_url(&screen.id) {
                Some(url) => {
                    value["url"] = url.as_str().into();
                    value["note"] = "Shows a custom URL: widgets are not visible on this screen.".into();
                }
                None => value["page"] = self.engine.active_id(Some(&screen.id)).into(),
            }
            value
        };
        let screens: Vec<_> = self.engine.connected().into_iter().map(describe).collect();
        let (profiles, active, ..) = self.engine.profile_menu();
        let profiles: Vec<_> = profiles.into_iter().map(|(id, name)| json!({ "id": id, "name": name })).collect();
        let library: Vec<_> = self.engine.widgets.items().iter().map(|widget| self.describe_widget(widget)).collect();
        json!({ "screens": screens, "widgets": library, "profiles": profiles, "activeProfile": active, "agents": self.sessions(), "cards": self.cards() })
    }

    fn widget_guide(&self) -> String {
        include_str!("../../docs/WIDGETS.md").into()
    }

    fn read_widget(&self, id: &str) -> ActionResult<String> {
        let widget = self.engine.widgets.find(id).ok_or_else(|| format!("No widget with id {id}"))?;
        std::fs::read_to_string(self.engine.widgets.library.folder.join(widget.file)).map_err(|e| e.to_string())
    }

    fn save_widget(&self, name: &str, source: &str, replacing: Option<&str>) -> ActionResult<SavedWidget> {
        let library = &self.engine.widgets;
        let file = match replacing {
            Some(id) => library.find(id).ok_or_else(|| format!("No widget with id {id}"))?.file,
            None => library.library.free_name(name),
        };
        let saved = library.write(&file, source.as_bytes()).map_err(|e| e.to_string())?;
        self.engine.reload_widgets()?;
        let error = saved.result.as_ref().err().map(|error| self.engine.describe_error(error));
        if error.is_none() {
            let language = self.engine.language();
            let title = t(&language, "Widget \"%@\" salvo por um agente").replace("%@", saved.title());
            self.notice(title, Some(&t(&language, "Arquivo %@").replace("%@", &file)));
        }
        Ok(SavedWidget { id: saved.id, file, error })
    }

    fn add_widget(&self, id: &str, screen: Option<&str>, options: Option<&Map<String, Value>>) -> ActionResult {
        let screen = self.screen(screen)?;
        let widget = self.engine.widgets.find(id).filter(|w| w.result.is_ok());
        let widget = widget.ok_or_else(|| format!("Unknown or broken widget {id}. Use get_desk to see ids and compile errors."))?;
        let instance = self.engine.add_widget(id, &screen.id, None)?;
        let instance = instance.ok_or_else(|| format!("No free space for this widget on screen {}", screen.index))?;
        if let Some(options) = options.filter(|options| !options.is_empty()) {
            self.engine.set_widget_options(&instance, Some(options.clone()), &screen.id, None)?;
        }
        let title = t(&self.engine.language(), "%@ posto na tela %lld por um agente");
        self.notice(title.replace("%@", widget.title()).replace("%lld", &screen.index.to_string()), None);
        let mut result = json!({ "instance": instance, "screen": screen.index });
        if let Some(item) = self.placements(&screen.id).into_iter().find(|item| item.id == instance) {
            (result["x"], result["y"], result["w"], result["h"]) = (item.x.into(), item.y.into(), item.w.into(), item.h.into());
        }
        if let Some(warning) = desk_notes::hidden(self.engine.with_settings(|s| s.shown_on(&screen.id))) {
            result["warning"] = warning.into();
        }
        Ok(result)
    }

    fn remove_widget(&self, instance: &str, screen: Option<&str>) -> ActionResult<()> {
        let screen = self.screen(screen)?;
        if !self.placements(&screen.id).iter().any(|item| item.id == instance) {
            return Err(format!("No widget instance {instance} on screen {}", screen.index));
        }
        self.engine.remove_widget(instance, &screen.id, None)
    }

    fn delete_widget(&self, id: &str) -> ActionResult<()> {
        let widget = self.engine.widgets.find(id).ok_or_else(|| format!("No widget with id {id}"))?;
        gallery::remove_from_library(&self.engine, &self.log, id)?;
        let language = self.engine.language();
        let title = t(&language, "Widget \"%@\" apagado por um agente").replace("%@", widget.title());
        self.notice(title, Some(t(&language, "O arquivo está na Lixeira.")));
        Ok(())
    }

    fn update_widget(&self, instance: &str, screen: Option<&str>, change: &WidgetChange) -> ActionResult {
        let screen = self.screen(screen)?;
        let item = self.engine.change_widget(instance, change, &screen.id)?;
        let widget = self.engine.widgets.find(&item.widget);
        let title = t(&self.engine.language(), "%@ mudado na tela %lld por um agente");
        let name = widget.as_ref().map_or(item.widget.as_str(), Widget::title);
        self.notice(title.replace("%@", name).replace("%lld", &screen.index.to_string()), None);
        Ok(json!({ "instance": item.id, "screen": screen.index, "x": item.x, "y": item.y, "w": item.w, "h": item.h }))
    }

    /// Página por URL fica de fora: pode ter dados de uma conta aberta.
    fn take_photo(&self, screen: Option<&str>, instance: Option<&str>) -> ActionResult<Vec<u8>> {
        let screen = self.screen(screen)?;
        let hidden = || format!("Screen {} shows a custom URL or nothing from DeskWeb: there is no picture of it", screen.index);
        let (grid, items) = self.engine.layout(&screen.id).filter(|_| self.engine.is_shown(&screen.id)).ok_or_else(hidden)?;
        let area = match instance {
            Some(id) => {
                let item = items.iter().find(|item| item.id == id);
                Some(grid.frame(item.ok_or_else(|| format!("No widget instance {id} in view on screen {}", screen.index))?))
            }
            None => None,
        };
        let window = self.windows.lock().unwrap().get(&screen.id).cloned().ok_or_else(hidden)?;
        let error = |e: tauri::Error| e.to_string();
        let page_width = f64::from(window.inner_size().map_err(error)?.width) / window.scale_factor().map_err(error)?;
        screenshot::crop(&native::capture(&window, PHOTO)?, page_width, area)
    }

    fn set_screen_url(&self, screen: Option<&str>, url: Option<&str>) -> ActionResult {
        let screen = self.screen(screen)?;
        if let Some(url) = url.filter(|url| parse_url(url).is_none()) {
            return Err(format!("Invalid URL: {url}"));
        }
        self.engine.change(|settings| {
            let profile = settings.profile_on(&screen.id).to_owned();
            settings.edit_profile(&profile, |p| {
                p.contents.remove(&screen.id); // senão a escolha feita em Telas esconderia a URL
                match url {
                    Some(url) => p.urls.insert(screen.id.clone(), url.trim().to_owned()),
                    None => p.urls.remove(&screen.id),
                };
            });
        })?;
        let language = self.engine.language();
        let title = match url {
            Some(_) => t(&language, "Tela {tela} mostrando outra página (por um agente)"),
            None => t(&language, "Tela {tela} voltou à página padrão (por um agente)"),
        };
        self.notice(title.replace("{tela}", &screen.index.to_string()), url);
        Ok(json!({ "screen": screen.index, "url": url }))
    }

    fn create_backup(&self, folder: Option<&str>) -> ActionResult {
        let file = self.backups.get().ok_or("DeskWeb is not ready")?.create_for_agent(folder, &self.home)?;
        let name = file.file_name().unwrap_or_default().to_string_lossy();
        self.notice(t(&self.engine.language(), "Backup criado por um agente").into(), Some(&name));
        Ok(json!({ "file": file }))
    }

    fn activate_profile(&self, wanted: &str) -> ActionResult {
        let (profiles, ..) = self.engine.profile_menu();
        let found = profiles.iter().find(|(id, name)| id == wanted || name.to_lowercase() == wanted.to_lowercase());
        let Some((id, name)) = found else {
            let names: Vec<_> = profiles.iter().map(|(_, name)| name.as_str()).collect();
            return Err(format!("No profile {wanted}. Profiles: {}", names.join(", ")));
        };
        self.engine.activate_profile(id)?;
        let screens = self.engine.connected(); // antes de travar os ajustes
        let language = self.engine.language();
        let shown = crate::tray::profile_name(&language, id, name);
        self.notice(t(&language, "Perfil %@ ativado por um agente").replace("%@", shown), None);
        let mut result = json!({ "activeProfile": id, "name": name });
        let kept: Vec<_> = self.engine.with_settings(|s| {
            let fixed = |screen: Screen| Some((screen.index, s.fixed_profile(&screen.id).filter(|p| p.id != *id)?.name.clone()));
            screens.into_iter().filter_map(fixed).collect()
        });
        if let Some(warning) = desk_notes::unchanged(&kept) {
            result["warning"] = warning.into();
        }
        Ok(result)
    }
}

#[tauri::command]
pub fn read_agents(agents: State<'_, Arc<Agents>>) -> Value {
    agents.view()
}

/// Vale na hora, como no Mac. O token só muda por `new_agent_token`.
#[tauri::command(async)]
pub fn save_agents(agents: State<'_, Arc<Agents>>, settings: Value) -> Result<Value, String> {
    let new = AgentSettings::from_value(&settings);
    agents.change(|current| *current = AgentSettings { token: std::mem::take(&mut current.token), ..new })?;
    Ok(agents.view())
}

#[tauri::command(async)]
pub fn new_agent_token(agents: State<'_, Arc<Agents>>) -> Result<Value, String> {
    agents.change(|settings| settings.token = AgentSettings::new_token())?;
    Ok(agents.view())
}

#[tauri::command(async)]
pub fn set_agent_hooks(agents: State<'_, Arc<Agents>>, agent: &str, on: bool) -> Result<Value, String> {
    let agent = Agent::from_id(agent).ok_or("agente desconhecido")?;
    let changed = match on {
        // Um plugin, que lê a porta e o token por conta própria.
        true if agent == Agent::OpenCode => {
            let connection = agents.config.join(agent_hooks::CONNECTION_FILE).display().to_string();
            agent_hooks::install_in(agent, &agents.home, &connection)
        }
        true => hook_program(agent).map_err(|e| HookError::Io(e.to_string())).and_then(|p| agent_hooks::install_in(agent, &agents.home, &p)),
        false => agent_hooks::remove_from(agent, &agents.home),
    };
    let language = agents.engine.language();
    changed.map_err(|error| match error {
        HookError::Unreadable => t(&language, "O ~/{arquivo} não está no formato esperado. Não mexi nele.").replace("{arquivo}", agent.file()),
        HookError::Conflict(line) => {
            t(&language, "O ~/.codex/config.toml já tem um notify de outro programa ({linha}). Não mexi nele.").replace("{linha}", &line)
        }
        HookError::Io(error) => error,
    })?;
    Ok(agents.view())
}

/// O que mudar num projeto; o que faltar fica como está.
#[derive(Deserialize)]
pub struct ProjectChange {
    alias: Option<String>,
    pinned: Option<bool>,
    muted: Option<bool>,
}

/// Apelido, fixar ou silenciar o projeto desta sessão.
#[tauri::command(async)]
pub fn edit_agent_project(agents: State<'_, Arc<Agents>>, session: &str, change: ProjectChange) -> Result<Value, String> {
    let stored = agents.received.lock().unwrap().agents.sessions().iter().find(|s| s.id == session).cloned();
    if let Some(stored) = stored {
        agents.change(|settings| {
            settings.edit_project(&stored, |project| {
                project.alias = change.alias.unwrap_or(std::mem::take(&mut project.alias));
                project.pinned = change.pinned.unwrap_or(project.pinned);
                project.muted = change.muted.unwrap_or(project.muted);
            })
        })?;
    }
    Ok(agents.view())
}

/// Vale até a sessão terminar.
#[tauri::command]
pub fn mute_agent_session(agents: State<'_, Arc<Agents>>, session: &str, muted: bool) -> Value {
    agents.edit(|r| r.agents.set_muted(session, muted));
    agents.view()
}

#[tauri::command]
pub fn forget_agents(agents: State<'_, Arc<Agents>>) -> Value {
    agents.edit(|r| std::mem::take(&mut r.agents) != AgentStore::default());
    agents.view()
}

/// Sem `id`, tira todos.
#[tauri::command]
pub fn remove_cards(agents: State<'_, Arc<Agents>>, id: Option<String>) -> Value {
    match id {
        Some(id) => _ = agents.remove_card(&id),
        None => agents.clear_cards(),
    }
    agents.view()
}
