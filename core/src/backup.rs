//! O arquivo `.deskwebbackup`, igual ao do Mac (BackupFile.swift): um ZIP sem compressão com JSON e os arquivos das
//! bibliotecas. Com senha, o ZIP inteiro vai num envelope AES-256-GCM com a chave derivada por PBKDF2-SHA256:
//! "DWBK" · versão (1 byte) · iterações (4, little-endian) · sal (16) · nonce, conteúdo e autenticação.

use crate::accounts::Account;
use crate::agenda::CalendarSource;
use crate::profile_automation::ProfileSchedule;
use crate::profiles::Profile;
use crate::settings::{read, texts};
use crate::time::{Seconds, iso};
use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};
use std::io::{Cursor, Read, Write};
use unicode_normalization::UnicodeNormalization;
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipArchive, ZipWriter};

pub const EXTENSION: &str = "deskwebbackup";
pub const MINIMUM_PASSWORD: usize = 8;

/// 2: com os registros dos widgets, que a 0.35.0 não conhece. Sem eles o arquivo continua 1 e abre nas versões antigas.
const FORMAT: u64 = 2;
/// Começo das chaves do `localStorage` em que os widgets registram (docs/WIDGETS.md).
const RECORDS_PREFIX: &str = "deskweb.registros.";
const MAGIC: &[u8] = b"DWBK";
const ENVELOPE: u8 = 1;
const HEADER: usize = 4 + 1 + 4 + SALT;
const SALT: usize = 16;
const NONCE: usize = 12;
const ITERATIONS: u32 = 600_000;
/// Um arquivo adulterado não pode travar o app derivando a chave.
const MAX_ITERATIONS: u32 = 10_000_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Section {
    Profiles,
    Wallpapers,
    Widgets,
    Records,
    Settings,
    Accounts,
}

impl Section {
    pub const ALL: [Self; 6] = [Self::Profiles, Self::Wallpapers, Self::Widgets, Self::Records, Self::Settings, Self::Accounts];
}

#[derive(Debug, PartialEq, Eq)]
pub enum BackupError {
    /// Não é um backup do DeskWeb, ou está danificado.
    Invalid,
    /// Feito por uma versão mais nova.
    Newer,
    PasswordRequired,
    WrongPassword,
    /// As chaves das contas só saem do app criptografadas.
    AccountsNeedPassword,
}

/// Uma tela conhecida quando o backup foi feito; as conectadas primeiro, na ordem.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupScreen {
    pub id: String,
    pub name: String,
}

#[derive(Clone, Debug, PartialEq)]
pub struct BackupProfiles {
    pub profiles: Vec<Profile>,
    pub active: String,
    pub schedule: ProfileSchedule,
    pub screens: Vec<BackupScreen>,
    /// Perfil fixo e apelido de cada tela.
    pub screen_profiles: BTreeMap<String, String>,
    pub aliases: BTreeMap<String, String>,
}

impl BackupProfiles {
    fn from_value(value: &Value) -> Option<Self> {
        let profiles: Vec<_> = value["profiles"].as_array()?.iter().filter_map(Profile::from_value).collect();
        Some(Self {
            active: read(value, "active").unwrap_or_else(|| Profile::DEFAULT_ID.into()),
            schedule: ProfileSchedule::from_value(&value["schedule"]),
            screens: read(value, "screens").unwrap_or_default(),
            screen_profiles: texts(&value["screenProfiles"]),
            aliases: texts(&value["aliases"]),
            profiles: Some(profiles).filter(|p| !p.is_empty())?,
        })
    }

    fn to_value(&self) -> serde_json::Result<Value> {
        let profiles: Vec<Value> = self.profiles.iter().map(Profile::to_value).collect::<Result<_, _>>()?;
        Ok(json!({ "profiles": profiles, "active": self.active, "schedule": self.schedule, "screens": self.screens,
            "screenProfiles": self.screen_profiles, "aliases": self.aliases }))
    }

    /// Widgets e URLs são gravados pelo id do monitor, que muda de um computador para outro. Cada tela conectada que o
    /// backup não conhece recebe uma cópia do que estava em uma tela dele que não está aqui, na mesma ordem.
    pub fn adapted(mut self, connected: &[String]) -> Self {
        let known: Vec<_> = self.screens.iter().map(|s| s.id.clone()).collect();
        let new = connected.iter().filter(|id| !known.contains(id));
        let free = known.iter().filter(|id| !connected.contains(id));
        for (target, source) in new.zip(free) {
            for profile in &mut self.profiles {
                if let Some(widgets) = profile.widgets.get(source).cloned() {
                    profile.widgets.insert(target.clone(), widgets);
                }
                if let Some(url) = profile.urls.get(source).cloned() {
                    profile.urls.insert(target.clone(), url);
                }
                if let Some(content) = profile.contents.get(source).cloned() {
                    profile.contents.insert(target.clone(), content);
                }
            }
            if let Some(profile) = self.screen_profiles.get(source).cloned() {
                self.screen_profiles.insert(target.clone(), profile);
            }
        }
        self
    }
}

/// Arquivos de uma biblioteca, por nome, e o que veio da galeria.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct BackupFiles {
    pub files: BTreeMap<String, Vec<u8>>,
    pub installs: Vec<Value>,
}

pub type Records = BTreeMap<String, String>;

/// Cada parte é nula quando não foi guardada.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Backup {
    pub app_version: String,
    /// "2026-12-23T15:00:00Z"
    pub created_at: String,
    pub profiles: Option<BackupProfiles>,
    pub wallpapers: Option<BackupFiles>,
    pub widgets: Option<BackupFiles>,
    /// O que os widgets registraram: chave → texto.
    pub records: Option<Records>,
    /// Como `Settings::backup` escreve.
    pub settings: Option<Value>,
    pub accounts: Option<Vec<Account>>,
    /// Vão com as contas, porque o endereço é secreto. O Mac usa os do próprio sistema e ignora.
    pub calendars: Option<Vec<CalendarSource>>,
}

impl Backup {
    pub fn new(app_version: &str, now: Seconds) -> Self {
        Self { app_version: app_version.into(), created_at: iso(now), ..Self::default() }
    }

    /// `None` = parte não guardada; `Some(None)` = não faz sentido contar.
    pub fn count(&self, section: Section) -> Option<Option<usize>> {
        match section {
            Section::Profiles => self.profiles.as_ref().map(|p| Some(p.profiles.len())),
            Section::Wallpapers => self.wallpapers.as_ref().map(|w| Some(w.files.len())),
            Section::Widgets => self.widgets.as_ref().map(|w| Some(w.files.len())),
            Section::Records => self.records.as_ref().map(|r| Some(r.len())),
            Section::Settings => self.settings.as_ref().map(|_| None),
            Section::Accounts => self.accounts.as_ref().map(|a| Some(a.len() + self.calendars.as_ref().map_or(0, Vec::len))),
        }
    }

    pub fn sections(&self) -> Vec<Section> {
        Section::ALL.into_iter().filter(|s| self.count(*s).is_some()).collect()
    }

    pub fn keeping(self, wanted: &[Section]) -> Self {
        let has = |section| wanted.contains(&section);
        Self {
            profiles: self.profiles.filter(|_| has(Section::Profiles)),
            wallpapers: self.wallpapers.filter(|_| has(Section::Wallpapers)),
            widgets: self.widgets.filter(|_| has(Section::Widgets)),
            records: self.records.filter(|_| has(Section::Records)),
            settings: self.settings.filter(|_| has(Section::Settings)),
            accounts: self.accounts.filter(|_| has(Section::Accounts)),
            calendars: self.calendars.filter(|_| has(Section::Accounts)),
            ..self
        }
    }

    pub fn encode(&self, password: &str) -> Result<Vec<u8>, BackupError> {
        if password.is_empty() && self.accounts.is_some() {
            return Err(BackupError::AccountsNeedPassword);
        }
        self.encode_with(password, ITERATIONS)
    }

    /// Só para a cópia do "Desfazer", que não sai do computador.
    pub fn encode_plain(&self) -> Result<Vec<u8>, BackupError> {
        self.encode_with("", ITERATIONS)
    }

    fn encode_with(&self, password: &str, iterations: u32) -> Result<Vec<u8>, BackupError> {
        let zip = self.zip().map_err(|_| BackupError::Invalid)?;
        if password.is_empty() {
            return Ok(zip);
        }
        let (mut salt, mut nonce) = ([0u8; SALT], [0u8; NONCE]);
        getrandom::fill(&mut salt).expect("o sistema não deu números aleatórios");
        getrandom::fill(&mut nonce).expect("o sistema não deu números aleatórios");
        let header = [MAGIC, &[ENVELOPE], &iterations.to_le_bytes(), &salt].concat();
        let sealed = cipher(password, &salt, iterations).encrypt(&Nonce::from(nonce), Payload { msg: &zip, aad: &header });
        Ok([&header[..], &nonce, &sealed.map_err(|_| BackupError::Invalid)?].concat())
    }

    fn zip(&self) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let manifest = json!({
            "format": if self.records.is_some() { FORMAT } else { 1 }, "appVersion": self.app_version, "createdAt": self.created_at, "sections": self.sections(),
        });
        let mut entries = vec![("backup.json".to_owned(), serde_json::to_vec(&manifest)?)];
        let mut add = |name: &str, data: Vec<u8>| entries.push((name.to_owned(), data));
        if let Some(profiles) = &self.profiles {
            add("perfis.json", serde_json::to_vec(&profiles.to_value()?)?);
        }
        if let Some(settings) = &self.settings {
            add("ajustes.json", serde_json::to_vec(settings)?);
        }
        if let Some(records) = &self.records {
            add("registros.json", serde_json::to_vec(records)?);
        }
        if let Some(accounts) = &self.accounts {
            add("contas.json", serde_json::to_vec(accounts)?);
            add("calendarios.json", serde_json::to_vec(self.calendars.as_deref().unwrap_or_default())?);
        }
        for (folder, library, _) in self.libraries() {
            let Some(library) = library else { continue };
            add(&format!("{folder}/galeria.json"), serde_json::to_vec(&library.installs)?);
            library.files.iter().for_each(|(name, data)| add(&format!("{folder}/{name}"), data.clone()));
        }
        let mut zip = ZipWriter::new(Cursor::new(Vec::new()));
        let options = SimpleFileOptions::default().compression_method(CompressionMethod::Stored);
        for (name, data) in entries {
            zip.start_file(name, options)?;
            zip.write_all(&data)?;
        }
        Ok(zip.finish()?.into_inner())
    }

    fn libraries(&self) -> [(&'static str, &Option<BackupFiles>, &'static str); 2] {
        [("widgets", &self.widgets, ".widget.vue"), ("papeis-de-parede", &self.wallpapers, ".wallpaper.vue")]
    }

    pub fn decode(data: &[u8], password: &str) -> Result<Self, BackupError> {
        if !is_encrypted(data) {
            return Self::unzip(data);
        }
        let (header, sealed) = data.split_at_checked(HEADER).ok_or(BackupError::Invalid)?;
        if header[4] != ENVELOPE {
            return Err(BackupError::Newer);
        }
        if password.is_empty() {
            return Err(BackupError::PasswordRequired);
        }
        let iterations = u32::from_le_bytes(header[5..9].try_into().expect("4 bytes"));
        let (nonce, sealed) = sealed.split_first_chunk::<NONCE>().ok_or(BackupError::Invalid)?;
        if !(1..=MAX_ITERATIONS).contains(&iterations) {
            return Err(BackupError::Invalid);
        }
        let zip = cipher(password, &header[9..], iterations).decrypt(&Nonce::from(*nonce), Payload { msg: sealed, aad: header });
        Self::unzip(&zip.map_err(|_| BackupError::WrongPassword)?)
    }

    fn unzip(data: &[u8]) -> Result<Self, BackupError> {
        let files = read_zip(data).ok_or(BackupError::Invalid)?;
        let json = |name: &str| match files.get(name) {
            Some(data) => serde_json::from_slice::<Value>(data).map(Some).map_err(|_| BackupError::Invalid),
            None => Ok(None),
        };
        let manifest = json("backup.json")?.ok_or(BackupError::Invalid)?;
        if manifest["format"].as_u64().ok_or(BackupError::Invalid)? > FORMAT {
            return Err(BackupError::Newer);
        }
        let profiles = json("perfis.json")?.map(|v| BackupProfiles::from_value(&v).ok_or(BackupError::Invalid)).transpose()?;
        let accounts = json("contas.json")?.map(|v| serde_json::from_value(v).map_err(|_| BackupError::Invalid)).transpose()?;
        let calendars = json("calendarios.json")?.map(|v| serde_json::from_value(v).map_err(|_| BackupError::Invalid)).transpose()?;
        let records: Option<Records> = json("registros.json")?.map(|v| serde_json::from_value(v).map_err(|_| BackupError::Invalid)).transpose()?;
        // Um arquivo adulterado não troca o resto do que a página guarda.
        if records.iter().flatten().any(|(key, _)| !key.starts_with(RECORDS_PREFIX)) {
            return Err(BackupError::Invalid);
        }
        let mut backup = Self {
            app_version: read(&manifest, "appVersion").ok_or(BackupError::Invalid)?,
            created_at: read(&manifest, "createdAt").ok_or(BackupError::Invalid)?,
            settings: json("ajustes.json")?,
            profiles,
            records,
            accounts,
            calendars,
            ..Self::default()
        };
        let library = |folder: &str, extension: &str| -> Result<Option<BackupFiles>, BackupError> {
            let Some(installs) = json(&format!("{folder}/galeria.json"))? else { return Ok(None) };
            let mut library = BackupFiles { installs: installs.as_array().cloned().ok_or(BackupError::Invalid)?, ..BackupFiles::default() };
            for (path, data) in &files {
                match path.strip_prefix(folder).and_then(|p| p.strip_prefix('/')) {
                    None | Some("galeria.json") => {}
                    Some(name) if is_safe(name, extension) => _ = library.files.insert(name.to_owned(), data.clone()),
                    Some(_) => return Err(BackupError::Invalid),
                }
            }
            Ok(Some(library))
        };
        let [widgets, wallpapers] = backup.libraries().map(|(folder, _, extension)| library(folder, extension));
        (backup.widgets, backup.wallpapers) = (widgets?, wallpapers?);
        // O que o manifesto promete tem que estar no arquivo.
        let promised: Vec<Section> = read(&manifest, "sections").ok_or(BackupError::Invalid)?;
        let found = backup.sections();
        let complete = !found.is_empty() && promised.len() == found.len() && found.iter().all(|s| promised.contains(s));
        if complete { Ok(backup) } else { Err(BackupError::Invalid) }
    }
}

pub fn is_encrypted(data: &[u8]) -> bool {
    data.starts_with(MAGIC)
}

/// Nome simples (sem pasta), visível e com a extensão da biblioteca: nada do backup grava fora da pasta dela.
pub fn is_safe(name: &str, extension: &str) -> bool {
    name.to_lowercase().ends_with(extension) && !name.starts_with('.') && !name.contains(['/', '\\', ':', '\0'])
}

fn read_zip(data: &[u8]) -> Option<HashMap<String, Vec<u8>>> {
    let mut zip = ZipArchive::new(Cursor::new(data)).ok()?;
    let mut files = HashMap::new();
    for index in 0..zip.len() {
        let mut file = zip.by_index(index).ok()?;
        let mut content = Vec::new();
        file.read_to_end(&mut content).ok()?;
        files.insert(file.name().ok()?.to_string(), content);
    }
    Some(files)
}

fn cipher(password: &str, salt: &[u8], iterations: u32) -> Aes256Gcm {
    // O mesmo texto digitado em teclados diferentes ("é" composto ou não) dá a mesma chave.
    let password: String = password.nfc().collect();
    let mut key = [0u8; 32];
    pbkdf2::pbkdf2_hmac::<sha2::Sha256>(password.as_bytes(), salt, iterations, &mut key);
    Aes256Gcm::new(&key.into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::Settings;
    use crate::testing::root;

    const PASSWORD: &str = "senha comprida";

    fn sample() -> Backup {
        let profiles = json!({
            "profiles": [
                { "id": "default", "name": "Padrão" },
                { "id": "casa", "name": "Casa", "urls": { "A": "https://a.test" }, "widgets": { "A": { "widgets": [{ "id": "w1" }] } } }
            ],
            "active": "casa", "schedule": {}, "screens": [{ "id": "A", "name": "Interna" }]
        });
        let files = |name: &str| BackupFiles { files: [(name.to_owned(), b"<widget/>".to_vec())].into(), installs: vec![] };
        Backup {
            profiles: BackupProfiles::from_value(&profiles),
            wallpapers: Some(files("céu.wallpaper.vue")),
            widgets: Some(files("relogio.widget.vue")),
            records: Some([("deskweb.registros.agua".to_owned(), "{\"2026-12-28\":[[1,200]]}".to_owned())].into()),
            settings: Some(Settings::default().backup()),
            accounts: Some(serde_json::from_value(json!([{ "id": "1", "service": "github", "name": "Teste", "url": "https://github.com", "key": "chave-ficticia" }])).unwrap()),
            calendars: Some(serde_json::from_value(json!([{ "id": "c", "name": "Casa", "url": "https://a.test/b.ics", "color": "#ff0000" }])).unwrap()),
            ..Backup::new("0.0.1", 1_800_000_000)
        }
    }

    #[test]
    fn goes_and_comes_back_with_and_without_password() {
        let backup = sample();
        assert_eq!(Backup::decode(&backup.encode_plain().unwrap(), "").unwrap(), backup);
        let sealed = backup.encode_with(PASSWORD, 1000).unwrap();
        assert_eq!(Backup::decode(&sealed, PASSWORD).unwrap(), backup);
        assert!(!sealed.windows(5).any(|w| w == b"chave"));
        assert_eq!(Backup::decode(&sealed, "").unwrap_err(), BackupError::PasswordRequired);
        assert_eq!(Backup::decode(&sealed, "outra").unwrap_err(), BackupError::WrongPassword);
        let composed = backup.encode_with("ação", 1000).unwrap();
        assert!(Backup::decode(&composed, "ac\u{327}a\u{303}o").is_ok());
        assert_eq!(backup.encode("").unwrap_err(), BackupError::AccountsNeedPassword);
        let partial = backup.keeping(&[Section::Settings]);
        assert_eq!(partial.sections(), [Section::Settings]);
        assert_eq!(Backup::decode(&partial.encode("").unwrap(), "").unwrap(), partial);
    }

    #[test]
    fn opens_the_file_made_on_the_mac() {
        let data = std::fs::read(root().join("contract/fixtures/mac.deskwebbackup")).unwrap();
        let backup = Backup::decode(&data, PASSWORD).unwrap();
        assert_eq!(backup.sections(), Section::ALL);
        assert_eq!((backup.app_version.as_str(), backup.created_at.as_str()), ("0.32.2", "2027-01-15T08:00:00Z"));
        let profiles = backup.profiles.unwrap();
        assert_eq!((profiles.active.as_str(), profiles.profiles[1].urls["A"].as_str()), ("casa", "https://a.test"));
        assert_eq!(backup.wallpapers.unwrap().files["céu.wallpaper.vue"], b"<wallpaper/>");
        assert_eq!(backup.records.unwrap()["deskweb.registros.agua"], r#"{"2026-12-28":[[1,200]]}"#);
        assert_eq!(backup.accounts.unwrap()[0].key, "chave-ficticia");
    }

    #[test]
    fn records_raise_the_format_and_stay_under_their_prefix() {
        let format = |backup: &Backup| {
            let files = read_zip(&backup.encode_plain().unwrap()).unwrap();
            serde_json::from_slice::<Value>(&files["backup.json"]).unwrap()["format"].clone()
        };
        assert_eq!(format(&sample()), 2);
        assert_eq!(format(&sample().keeping(&[Section::Widgets])), 1); // abre na 0.35.0
        let evil = Backup { records: Some([("deskweb.kanban.me".into(), "x".into())].into()), ..sample() };
        assert_eq!(Backup::decode(&evil.encode_plain().unwrap(), ""), Err(BackupError::Invalid));
    }

    /// Refaz o arquivo que o teste do Mac abre: `cargo test -p deskweb-core -- --ignored writes_the_file`.
    #[test]
    #[ignore = "só para refazer o exemplo"]
    fn writes_the_file_the_mac_opens() {
        std::fs::write(root().join("contract/fixtures/windows.deskwebbackup"), sample().encode_with(PASSWORD, 1000).unwrap()).unwrap();
    }

    #[test]
    fn damaged_or_hostile_files_are_refused() {
        let plain = sample().encode_plain().unwrap();
        for size in (0..plain.len()).step_by(97) {
            assert!(Backup::decode(&plain[..size], "").is_err());
        }
        assert_eq!(Backup::decode(b"DWBK", "x").unwrap_err(), BackupError::Invalid);
        assert_eq!(Backup::decode(&[b"DWBK\x09" as &[u8], &[0; 60]].concat(), "x").unwrap_err(), BackupError::Newer);
        let mut endless = sample().encode_with(PASSWORD, 1000).unwrap();
        endless[5..9].copy_from_slice(&u32::MAX.to_le_bytes());
        assert_eq!(Backup::decode(&endless, PASSWORD).unwrap_err(), BackupError::Invalid);
        let mut outside = sample();
        outside.widgets = Some(BackupFiles { files: [("../fora.widget.vue".to_owned(), vec![])].into(), installs: vec![] });
        assert_eq!(Backup::decode(&outside.encode_plain().unwrap(), "").unwrap_err(), BackupError::Invalid);
        assert!(is_safe("Meu relógio.widget.vue", ".widget.vue") && !is_safe("C:\\a.widget.vue", ".widget.vue") && !is_safe(".widget.vue", ".widget.vue"));
    }

    #[test]
    fn restores_profiles_and_settings_on_other_screens() {
        let mut settings = Settings::default();
        settings.agents.token = "dw_daqui".into();
        let mut other = Settings::default();
        other.metrics.interval = 10;
        (other.agents.token, other.agents.enabled) = ("dw_de_la".into(), true);
        assert!(!other.backup().to_string().contains("dw_de_la"));
        settings.restore(&other.backup());
        assert_eq!((settings.metrics.interval, settings.agents.enabled, settings.agents.token.as_str()), (10, true, "dw_daqui"));

        settings.restore_profiles(sample().profiles.unwrap(), &["Z".into(), "Y".into()]);
        assert_eq!((settings.active_profile(), settings.pages.url("Z"), settings.pages.url("Y")), ("casa", Some("https://a.test"), None));
        assert_eq!(settings.pages.names["A"], "Interna");
        let screens = settings.backup_profiles(&[BackupScreen { id: "Z".into(), name: "Dell".into() }]).screens;
        assert_eq!(screens.iter().map(|s| s.id.as_str()).collect::<Vec<_>>(), ["Z", "A"]);
    }
}
