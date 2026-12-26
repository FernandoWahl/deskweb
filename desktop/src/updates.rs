//! Avisa quando há versão nova no GitHub, mostra as notas e, quando a pessoa pede, baixa, confere a assinatura e instala.

use crate::engine::Engine;
use crate::log::Log;
use crate::texts::t;
use crate::{interaction, settings_window, tray};
use deskweb_core::http::{Client, FetchError, Request, Stream, check_status};
use deskweb_core::time::now;
use deskweb_core::updates::{self, REPOSITORY, Release, UPDATE_KEY};
use serde_json::{Value, json};
use std::io::Read;
use std::process::Command;
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Duration;
use tauri::{AppHandle, State, Url};

/// `DESKWEB_VERSAO=0.32.2`: finge ser outra versão, para testar o aviso e as notas.
static CURRENT: LazyLock<String> =
    LazyLock::new(|| std::env::var("DESKWEB_VERSAO").unwrap_or_else(|_| env!("CARGO_PKG_VERSION").into()));
const HOUR: Duration = Duration::from_secs(60 * 60);

#[derive(Default)]
enum Check {
    #[default]
    Idle,
    Checking,
    UpToDate(u64),
    Available(Release),
    Failed(FetchError),
}

pub struct Updates {
    engine: Arc<Engine>,
    log: Arc<Log>,
    app: AppHandle,
    check: Mutex<Check>,
    /// Notas da versão em uso, para a janela "O que há de novo".
    news: Mutex<Option<Release>>,
}

impl Updates {
    pub fn new(engine: Arc<Engine>, log: Arc<Log>, app: AppHandle) -> Arc<Self> {
        Arc::new(Self { engine, log, app, check: Mutex::default(), news: Mutex::default() })
    }

    /// Mostra as notas se o app acabou de ser atualizado e, a cada hora, vê se é dia de procurar versão nova.
    pub fn watch(self: &Arc<Self>) {
        let updates = Arc::clone(self);
        std::thread::spawn(move || {
            updates.show_news_if_updated();
            loop {
                let (automatic, last) = updates.engine.with_settings(|s| (s.updates.automatic, s.updates.last_check));
                if automatic && updates::is_due(last, now()) {
                    updates.check();
                }
                std::thread::sleep(HOUR);
            }
        });
    }

    fn check(&self) {
        {
            let mut check = self.check.lock().unwrap();
            if matches!(*check, Check::Checking) {
                return;
            }
            *check = Check::Checking;
        }
        let result = match updates::newer_release(&*self.engine.http, &CURRENT) {
            Ok(Some(release)) => Check::Available(release),
            Ok(None) => Check::UpToDate(now()),
            Err(error) => {
                self.log.write(&format!("busca de atualização: {error:?}"));
                Check::Failed(error)
            }
        };
        *self.check.lock().unwrap() = result;
        // Se não gravar, `change` já anota no registro.
        let _ = self.engine.change(|s| s.updates.last_check = Some(now()));
        tray::refresh(&self.app);
    }

    /// A versão nova, se houver.
    pub fn available(&self) -> Option<String> {
        match &*self.check.lock().unwrap() {
            Check::Available(release) => release.version().map(|v| v.to_string()),
            _ => None,
        }
    }

    /// Baixa o instalador, confere a assinatura e o abre em silêncio. Ele troca os arquivos e reabre o app.
    fn install(&self) -> Result<(), String> {
        let release = match &*self.check.lock().unwrap() {
            Check::Available(release) => release.clone(),
            _ => return Ok(()),
        };
        let language = self.engine.language();
        let version = release.version().ok_or("versão ilegível")?;
        let file = format!("DeskWeb-{version}-setup.exe");
        let address = format!("https://github.com/{REPOSITORY}/releases/download/{}/{file}", release.tag_name);
        let get = |url: &str| download(url).map_err(|error| message(&language, error).to_owned());
        let signature = get(&format!("{address}.sig"))?;
        let data = get(&address)?;
        if !updates::is_genuine(&file, &data, &String::from_utf8_lossy(&signature), UPDATE_KEY) {
            return Err(t(&language, "A assinatura não confere, e nada foi instalado. Baixe pela página do release.").into());
        }
        let path = std::env::temp_dir().join(file);
        std::fs::write(&path, data).map_err(|e| e.to_string())?;
        self.log.write(&format!("atualizando para {version}"));
        Command::new(path).args(["/S", "/REABRIR"]).spawn().map_err(|e| e.to_string())?;
        self.app.exit(0);
        Ok(())
    }

    pub fn open_page(&self) {
        let url = match &*self.check.lock().unwrap() {
            Check::Available(release) => release.html_url.clone(),
            _ => format!("https://github.com/{REPOSITORY}/releases"),
        };
        open(&url);
    }

    fn show_news_if_updated(&self) {
        let seen = self.engine.with_settings(|s| s.updates.last_seen.clone());
        if updates::was_updated(seen.as_deref(), &CURRENT) && self.fetch_news() {
            settings_window::open_news(&self.app);
        }
        // Sem notas (ou sem rede), não insiste a cada abertura: dá para abrir pela bandeja.
        if seen.as_deref() != Some(CURRENT.as_str()) {
            let _ = self.engine.change(|s| s.updates.last_seen = Some(CURRENT.clone()));
        }
    }

    /// Pela bandeja: as notas da versão em uso ou, sem elas, a página dos releases.
    pub fn show_news(self: &Arc<Self>) {
        let updates = Arc::clone(self);
        std::thread::spawn(move || {
            if updates.fetch_news() {
                settings_window::open_news(&updates.app);
            } else {
                open(&format!("https://github.com/{REPOSITORY}/releases"));
            }
        });
    }

    fn fetch_news(&self) -> bool {
        let release = updates::release_of(&*self.engine.http, &CURRENT).unwrap_or_else(|error| {
            self.log.write(&format!("notas da versão: {error:?}"));
            None
        });
        let found = release.is_some();
        *self.news.lock().unwrap() = release;
        found
    }

    fn describe(&self) -> Value {
        let language = self.engine.language();
        let (state, detail) = match &*self.check.lock().unwrap() {
            Check::Idle => ("idle", Value::Null),
            Check::Checking => ("checking", Value::Null),
            Check::UpToDate(time) => ("upToDate", json!(time * 1000)),
            Check::Available(release) => ("available", json!(release.version().map(|v| v.to_string()))),
            Check::Failed(error) => ("failed", json!(message(&language, *error))),
        };
        json!({ "automatic": self.engine.with_settings(|s| s.updates.automatic), "state": state, "detail": detail })
    }
}

/// Sem limite de tempo total: o instalador pode demorar numa rede lenta.
fn download(url: &str) -> Result<Vec<u8>, FetchError> {
    let (status, body) = Client::for_streams().open(&Request::get(url))?;
    check_status(status)?;
    let mut data = Vec::new();
    body.take(200 << 20).read_to_end(&mut data).map_err(|_| FetchError::Offline)?;
    Ok(data)
}

/// O endereço vem da resposta do GitHub: só abre se for mesmo do repositório.
fn open(address: &str) {
    if let Ok(url) = Url::parse(address)
        && address.starts_with(&format!("https://github.com/{REPOSITORY}/"))
    {
        interaction::open_externally(&url);
    }
}

fn message(language: &str, error: FetchError) -> &str {
    match error {
        FetchError::Offline | FetchError::Timeout => t(language, "Sem conexão"),
        FetchError::RateLimited => t(language, "Muitas consultas ao GitHub. Tente mais tarde."),
        FetchError::Unavailable | FetchError::InvalidResponse => t(language, "Resposta inesperada do GitHub."),
    }
}

#[tauri::command]
pub fn read_updates(updates: State<'_, Arc<Updates>>) -> Value {
    updates.describe()
}

#[tauri::command(async)]
pub fn check_updates(updates: State<'_, Arc<Updates>>) -> Value {
    updates.check();
    updates.describe()
}

#[tauri::command]
pub fn set_automatic_updates(updates: State<'_, Arc<Updates>>, on: bool) -> Result<bool, String> {
    updates.engine.change(|s| s.updates.automatic = on)?;
    Ok(on)
}

#[tauri::command(async)]
pub fn install_update(updates: State<'_, Arc<Updates>>) -> Result<(), String> {
    updates.install()
}

#[tauri::command]
pub fn open_release(updates: State<'_, Arc<Updates>>) {
    updates.open_page();
}

#[tauri::command]
pub fn read_news(updates: State<'_, Arc<Updates>>) -> Value {
    let notes = updates.news.lock().unwrap().as_ref().and_then(|r| r.body.clone()).unwrap_or_default();
    json!({ "version": *CURRENT, "notes": notes })
}
