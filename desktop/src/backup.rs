//! Ajustes › Backup (BackupController.swift): criar o arquivo, restaurar de um e desfazer.

use crate::accounts::Accounts;
use crate::agents::Agents;
use crate::engine::Engine;
use crate::log::Log;
use crate::native::{self, dialog::{self, FileKind}};
use crate::settings_window;
use crate::texts::t;
use deskweb_core::auto_backup::{AutoBackup, RETRY_AFTER};
use deskweb_core::backup::{Backup, BackupError, EXTENSION, Records, Section, is_encrypted};
use serde_json::{Map, Value, json};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, mpsc};
use std::time::{Duration, Instant};
use std::{fs, io};
use tauri::webview::PageLoadEvent;
use tauri::{AppHandle, Manager, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder};

/// A cópia de antes da restauração guarda as contas sem senha, então tem prazo.
const UNDO_LIFETIME: Duration = Duration::from_secs(7 * 24 * 3600);
const PURGE_EVERY: Duration = Duration::from_secs(6 * 3600);
const CHECK_EVERY: Duration = Duration::from_secs(60);
const PAGE_TIMEOUT: Duration = Duration::from_secs(20);

/// Passos da restauração.
enum Phase {
    Idle,
    Password { wrong: bool },
    Choose(Box<Backup>),
    Done,
    Failed(String),
}

struct Restore {
    phase: Phase,
    file: String,
    data: Vec<u8>,
}

/// A última falha do backup automático e quando ela foi.
type AutoError = Option<(String, Instant)>;

pub struct Backups {
    app: AppHandle,
    engine: Arc<Engine>,
    log: Arc<Log>,
    undo: PathBuf,
    restore: Mutex<Restore>,
    /// Preso enquanto um backup automático é feito: um de cada vez.
    auto: Mutex<AutoError>,
}

impl Backups {
    pub fn new(app: AppHandle, engine: Arc<Engine>, log: Arc<Log>, config: &Path) -> Arc<Self> {
        let restore = Mutex::new(Restore { phase: Phase::Idle, file: String::new(), data: Vec::new() });
        let backups = Arc::new(Self { app, engine, log, undo: config.join(format!("antes-da-restauracao.{EXTENSION}")), restore, auto: Mutex::default() });
        let daily = Arc::clone(&backups);
        std::thread::spawn(move || {
            loop {
                std::thread::sleep(CHECK_EVERY);
                daily.run_if_due();
            }
        });
        let purging = Arc::clone(&backups);
        std::thread::spawn(move || {
            loop {
                if let Err(error) = purging.purge_undo() {
                    purging.log.write(&format!("cópia do Desfazer não apagada: {error}"));
                }
                std::thread::sleep(PURGE_EVERY);
            }
        });
        backups
    }

    fn purge_undo(&self) -> io::Result<()> {
        let modified = match fs::metadata(&self.undo) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(()),
            data => data?.modified()?,
        };
        // Relógio atrasado: ainda não venceu.
        if modified.elapsed().unwrap_or_default() >= UNDO_LIFETIME { fs::remove_file(&self.undo) } else { Ok(()) }
    }

    fn run_if_due(&self) {
        let mut error = self.auto.lock().unwrap();
        let waiting = error.as_ref().is_some_and(|(_, at)| at.elapsed() < Duration::from_secs(RETRY_AFTER));
        let auto = self.engine.with_settings(|s| s.auto_backup.clone());
        let now = jiff::ZonedDateTime::now();
        if waiting || !auto.is_due(&now) {
            return;
        }
        *error = self.run(auto, &now).err().map(|reason| {
            self.log.write(&format!("backup automático falhou: {reason}"));
            (self.failure("Não foi possível criar o backup: {erro}", reason), Instant::now())
        });
    }

    fn run(&self, auto: AutoBackup, now: &jiff::ZonedDateTime) -> Result<(), String> {
        let folder = PathBuf::from(&auto.folder);
        let name = self.write("auto", &folder, now)?;
        let remove = |old: &str| match fs::remove_file(folder.join(old)) {
            Err(error) => error.kind() == io::ErrorKind::NotFound,
            Ok(()) => true,
        };
        self.engine.change(|settings| {
            // A pessoa pode ter trocado a pasta no meio.
            if settings.auto_backup.folder == auto.folder {
                settings.auto_backup.finish(name, deskweb_core::time::now(), remove);
            }
        })
    }

    /// A pedido de um agente. Fica fora da conta dos automáticos: repetir o pedido não apaga nenhum.
    pub fn create_for_agent(&self, asked: Option<&str>, home: &Path) -> Result<PathBuf, String> {
        let _one_at_a_time = self.auto.lock().unwrap();
        let folder = self.engine.with_settings(|s| s.auto_backup.agent_folder(asked, home))?;
        if !folder.is_dir() {
            return Err(format!("Folder not found: {}. Ask the user for an existing folder.", folder.display()));
        }
        Ok(folder.join(self.write("mcp", &folder, &jiff::ZonedDateTime::now())?))
    }

    fn write(&self, kind: &str, folder: &Path, now: &jiff::ZonedDateTime) -> Result<String, String> {
        let sections: Vec<_> = Section::ALL.into_iter().filter(|s| *s != Section::Accounts).collect();
        let backup = Backup { records: Some(self.read_records()?), ..self.engine.backup()? }.keeping(&sections);
        let name = AutoBackup::name(kind, now, |name| folder.join(name).exists());
        save(&backup, "", &folder.join(&name))?;
        Ok(name)
    }

    /// Os registros dos widgets ficam no armazenamento das páginas, e os Ajustes podem estar fechados: uma janela
    /// invisível com a mesma origem os lê.
    fn read_records(&self) -> Result<Records, String> {
        let (send, receive) = mpsc::channel();
        let builder = WebviewWindowBuilder::new(&self.app, "registros", WebviewUrl::App("error.html".into()))
            .initialization_script("window.deskwebError = {};")
            .on_page_load(move |window, page| {
                if page.event() == PageLoadEvent::Finished {
                    let send = send.clone();
                    // Se falhar, quem espera desiste no prazo.
                    let _ = window.eval_with_callback(READ_RECORDS, move |json| _ = send.send(json));
                }
            })
            .skip_taskbar(true)
            .focused(false)
            .visible(false);
        #[cfg(windows)]
        let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
        let window = builder.build().map_err(|e| e.to_string())?;
        let json = receive.recv_timeout(PAGE_TIMEOUT);
        window.destroy().map_err(|e| e.to_string())?;
        serde_json::from_str(&json.map_err(|_| "a página dos registros não respondeu")?).map_err(|e| e.to_string())
    }

    /// `text`, no idioma da pessoa, com o motivo no fim.
    fn failure(&self, text: &str, error: impl ToString) -> String {
        t(&self.engine.language(), text).replace("{erro}", &error.to_string())
    }

    fn view(&self) -> Value {
        let restore = self.restore.lock().unwrap();
        let phase = match &restore.phase {
            Phase::Idle => json!({ "kind": "idle" }),
            Phase::Password { wrong } => json!({ "kind": "password", "wrong": wrong }),
            Phase::Choose(backup) => {
                json!({ "kind": "choose", "sections": counts(backup), "createdAt": backup.created_at, "appVersion": backup.app_version })
            }
            Phase::Done => json!({ "kind": "done" }),
            Phase::Failed(message) => json!({ "kind": "failed", "message": message }),
        };
        let available = self.engine.backup().map(|backup| counts(&backup));
        let mut auto = json!(self.engine.with_settings(|s| s.auto_backup.clone()));
        auto["error"] = json!(self.auto.lock().unwrap().as_ref().map(|(message, _)| message));
        json!({ "available": available.unwrap_or_default(), "canUndo": self.undo.exists(), "file": restore.file, "phase": phase, "auto": auto })
    }

    fn fail(&self, message: String) {
        self.restore.lock().unwrap().phase = Phase::Failed(message);
    }

    /// Lê um arquivo escolhido, arrastado ou aberto pelo Explorador.
    pub fn open(&self, path: &Path) {
        let read = fs::read(path);
        let mut restore = self.restore.lock().unwrap();
        restore.file = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
        restore.data = Vec::new();
        restore.phase = match read {
            Ok(data) if is_encrypted(&data) => {
                restore.data = data;
                Phase::Password { wrong: false }
            }
            Ok(data) => self.decode(&data, ""),
            Err(error) => Phase::Failed(error.to_string()),
        };
    }

    fn decode(&self, data: &[u8], password: &str) -> Phase {
        let language = self.engine.language();
        match Backup::decode(data, password) {
            Ok(backup) => Phase::Choose(backup.into()),
            Err(BackupError::PasswordRequired) => Phase::Password { wrong: false },
            Err(BackupError::WrongPassword) => Phase::Password { wrong: true },
            Err(BackupError::Newer) => {
                Phase::Failed(t(&language, "Este backup foi feito por uma versão mais nova do DeskWeb. Atualize o app e tente de novo.").into())
            }
            Err(_) => Phase::Failed(t(&language, "O arquivo não é um backup do DeskWeb ou está danificado. Nada mudou neste computador.").into()),
        }
    }

    /// Mostra a tela do backup com o arquivo já aberto.
    pub fn open_and_show(&self, path: &Path) {
        self.open(path);
        settings_window::open_at(&self.app, "backup");
        settings_window::refresh(&self.app);
    }

    fn apply(&self, backup: Backup) -> Result<(), String> {
        self.engine.restore(backup)?;
        self.app.state::<Arc<Agents>>().reload()?;
        self.app.state::<Arc<Accounts>>().reload();
        Ok(())
    }

    /// Guarda o estado atual e só então troca. Se algo falhar no meio, volta ao que era.
    /// Os registros dos widgets ficam na página: ela manda os atuais e grava os que voltam daqui.
    fn restore(&self, sections: &[Section], records: Records) -> Option<Records> {
        let mut restore = self.restore.lock().unwrap();
        let Phase::Choose(backup) = std::mem::replace(&mut restore.phase, Phase::Idle) else { return None };
        let mut wanted = backup.keeping(sections);
        let restored = wanted.records.take();
        restore.data = Vec::new();
        let keep = || -> Result<Backup, String> {
            let before = Backup { records: Some(records), ..self.engine.backup()? };
            let data = before.encode_plain().map_err(|_| "backup".to_owned())?;
            fs::write(&self.undo, data).map_err(|e| e.to_string())?;
            Ok(before)
        };
        restore.phase = match keep() {
            Err(error) => {
                Phase::Failed(self.failure("Não foi possível guardar o estado atual, então nada foi restaurado: {erro}", error))
            }
            Ok(before) => match self.apply(wanted) {
                Ok(()) => Phase::Done,
                Err(error) => {
                    self.log.write(&format!("restauração falhou: {error}"));
                    Phase::Failed(match self.apply(before) {
                        Ok(()) => self.failure("A restauração falhou, e o DeskWeb voltou ao que era: {erro}", error),
                        Err(error) => self.failure("A restauração falhou no meio. Use Desfazer restauração para voltar ao que era: {erro}", error),
                    })
                }
            },
        };
        restored.filter(|_| matches!(restore.phase, Phase::Done))
    }

    fn undo(&self) -> Result<Option<Records>, String> {
        let data = fs::read(&self.undo).map_err(|e| e.to_string())?;
        let mut before = Backup::decode(&data, "").map_err(|e| format!("{e:?}"))?;
        let records = before.records.take();
        self.apply(before)?;
        fs::remove_file(&self.undo).map_err(|e| e.to_string())?;
        self.restore.lock().unwrap().phase = Phase::Idle;
        Ok(records)
    }
}

/// Quantos itens há em cada parte guardada; nulo nos ajustes, que não se contam.
fn counts(backup: &Backup) -> Value {
    let entry = |section| Some((serde_json::to_value(section).ok()?.as_str()?.to_owned(), json!(backup.count(section)?)));
    Value::Object(Section::ALL.into_iter().filter_map(entry).collect::<Map<_, _>>())
}

/// O que a página deve gravar no armazenamento dela.
fn with_records(mut view: Value, records: Option<Records>) -> Value {
    view["records"] = json!(records);
    view
}

/// Reabre antes de gravar: um backup que não volta é pior que nenhum.
fn save(backup: &Backup, password: &str, path: &Path) -> Result<(), String> {
    let data = backup.encode(password).map_err(|e| format!("{e:?}"))?;
    if Backup::decode(&data, password).ok().as_ref() != Some(backup) {
        return Err("a conferência do arquivo falhou".into());
    }
    fs::write(path, data).map_err(|e| e.to_string())
}

/// O mesmo que `readRecords` (web/src/settings/records.ts).
const READ_RECORDS: &str = "Object.fromEntries(Object.entries(localStorage).filter(([key]) => key.startsWith('deskweb.registros.')))";

const KIND: FileKind = FileKind { name: "DeskWeb", extension: EXTENSION };

#[tauri::command(async)]
pub fn read_backup(backups: State<'_, Arc<Backups>>) -> Value {
    backups.view()
}

/// Pergunta onde salvar e grava. Devolve o caminho, ou nada se a pessoa cancelar.
#[tauri::command(async)]
pub fn create_backup(
    window: WebviewWindow,
    backups: State<'_, Arc<Backups>>,
    sections: Vec<Section>,
    password: &str,
    records: Records,
) -> Result<Option<PathBuf>, String> {
    let day = jiff::ZonedDateTime::now().strftime("%Y-%m-%d").to_string();
    let Some(path) = dialog::save_file(native::window_handle(&window), KIND, &format!("DeskWeb {day}.{EXTENSION}"))? else { return Ok(None) };
    let create = || save(&Backup { records: Some(records), ..backups.engine.backup()? }.keeping(&sections), password, &path);
    create().map_err(|error| backups.failure("Não foi possível criar o backup: {erro}", error))?;
    Ok(Some(path))
}

/// Mostra no Explorador um backup que acabou de ser criado.
#[tauri::command(async)]
pub fn show_backup(path: PathBuf) -> Result<(), String> {
    if path.extension().is_none_or(|e| e != EXTENSION) || !path.is_file() {
        return Err("não é um backup".into());
    }
    native::show_in_folder(&path)
}

#[tauri::command(async)]
pub fn choose_backup(window: WebviewWindow, backups: State<'_, Arc<Backups>>) -> Result<Value, String> {
    if let Some(path) = dialog::open_file(native::window_handle(&window), KIND)? {
        backups.open(&path);
    }
    Ok(backups.view())
}

#[tauri::command(async)]
pub fn unlock_backup(backups: State<'_, Arc<Backups>>, password: &str) -> Value {
    let data = backups.restore.lock().unwrap().data.clone();
    let phase = backups.decode(&data, password);
    let mut restore = backups.restore.lock().unwrap();
    // Se a pessoa abriu outro arquivo enquanto isso, esta resposta não vale mais.
    if restore.data == data {
        restore.phase = phase;
    }
    drop(restore);
    backups.view()
}

#[tauri::command(async)]
pub fn restore_backup(backups: State<'_, Arc<Backups>>, sections: Vec<Section>, records: Records) -> Value {
    let records = backups.restore(&sections, records);
    with_records(backups.view(), records)
}

#[tauri::command(async)]
pub fn undo_restore(backups: State<'_, Arc<Backups>>) -> Value {
    let records = backups.undo().unwrap_or_else(|error| {
        backups.fail(backups.failure("Não foi possível desfazer: {erro}", error));
        None
    });
    with_records(backups.view(), records)
}

#[tauri::command(async)]
pub fn delete_undo(backups: State<'_, Arc<Backups>>) -> Value {
    if let Err(error) = fs::remove_file(&backups.undo) {
        backups.fail(backups.failure("Não foi possível apagar a cópia: {erro}", error));
    }
    backups.view()
}

/// Volta ao começo da restauração, sem nada aberto.
#[tauri::command(async)]
pub fn close_backup(backups: State<'_, Arc<Backups>>) -> Value {
    *backups.restore.lock().unwrap() = Restore { phase: Phase::Idle, file: String::new(), data: Vec::new() };
    backups.view()
}

/// Uma mudança pode ser o conserto de uma falha: tenta na hora, e a resposta já traz o resultado.
fn change_auto(backups: &Backups, change: impl FnOnce(&mut AutoBackup)) -> Result<Value, String> {
    *backups.auto.lock().unwrap() = None;
    backups.engine.change(|settings| change(&mut settings.auto_backup))?;
    backups.run_if_due();
    Ok(backups.view())
}

#[tauri::command(async)]
pub fn save_auto_backup(backups: State<'_, Arc<Backups>>, enabled: bool, time: i64, keep: usize) -> Result<Value, String> {
    change_auto(&backups, |auto| auto.set(enabled, time, keep, deskweb_core::time::now()))
}

/// Pergunta a pasta. Sem escolha, nada muda.
#[tauri::command(async)]
pub fn choose_auto_folder(window: WebviewWindow, backups: State<'_, Arc<Backups>>) -> Result<Value, String> {
    let Some(folder) = dialog::open_folder(native::window_handle(&window))? else { return Ok(backups.view()) };
    change_auto(&backups, |auto| auto.use_folder(folder.to_string_lossy().into_owned()))
}
