//! Galeria de widgets ou de papéis de parede (Gallery.swift, GalleryService.swift): lê a lista do repositório, instala e
//! atualiza os arquivos na pasta da pessoa e lembra a versão e o SHA-256 de cada um, para avisar de versão nova e saber
//! se a pessoa mudou o arquivo.

use crate::http::{FetchError, Http, Request};
use crate::library::{Library, base_name};
use crate::settings::write_atomically;
use crate::time::{Seconds, now};
use crate::updates::{REPOSITORY, Version};
use crate::widget_compiler::runs_here;
use crate::widget_library::{manifest_name, renamed};
use serde::{Deserialize, Deserializer, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::path::PathBuf;
use std::sync::{Mutex, MutexGuard};
use std::{fs, io};

/// De onde vem: a pasta do repositório, a lista dentro do `index.json` e as categorias que esta versão conhece.
pub struct Source {
    folder: &'static str,
    list: &'static str,
    categories: &'static [&'static str],
    /// No fim do nome do arquivo que `keep_copy` grava.
    copy: &'static str,
}

pub const WIDGETS: Source = Source { folder: "gallery", list: "widgets", categories: &["mac", "sky", "time", "productivity"], copy: "minha" };
pub const WALLPAPERS: Source = Source { folder: "wallpapers", list: "wallpapers", categories: &["sky", "clock", "system", "ambient"], copy: "meu" };

/// Nome, descrição e novidades em outro idioma. O que faltar fica em português.
#[derive(Clone, Debug, Default, PartialEq, Deserialize)]
struct Text {
    name: Option<String>,
    description: Option<String>,
    changes: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Entry {
    pub id: String,
    pub name: String,
    #[serde(default)]
    description: String,
    category: String,
    /// Lugar no menu da Galeria de widgets: "computer.network". Quem conhece os nomes é a página (gallery.ts).
    #[serde(default)]
    group: Option<String>,
    pub version: String,
    /// Arquivo dentro da pasta da galeria.
    pub file: String,
    /// Tamanho padrão, em quadros: colunas e linhas.
    #[serde(default)]
    size: Vec<u32>,
    #[serde(default)]
    network: bool,
    /// Responde a cliques (papéis de parede).
    #[serde(default)]
    interactive: bool,
    #[serde(default)]
    capabilities: Vec<String>,
    /// Serve para a tela de bloqueio.
    #[serde(default, rename = "lockScreen")]
    lock_screen: bool,
    changes: Option<String>,
    author: Option<String>,
    github: Option<String>,
    preview: Option<String>,
    #[serde(default, skip_serializing)]
    platform: Option<String>,
    #[serde(default, skip_serializing, deserialize_with = "texts")]
    localized: BTreeMap<String, Text>,
}

/// Tradução malformada não tira o item da lista: só fica em português.
fn texts<'de, D: Deserializer<'de>>(deserializer: D) -> Result<BTreeMap<String, Text>, D::Error> {
    Ok(serde_json::from_value(Value::deserialize(deserializer)?).unwrap_or_default())
}

impl Entry {
    fn translated(mut self, language: &str) -> Self {
        if let Some(text) = self.localized.remove(language) {
            self.name = text.name.unwrap_or(self.name);
            self.description = text.description.unwrap_or(self.description);
            self.changes = text.changes.or(self.changes);
        }
        self
    }
}

fn is_name(text: &str, limit: usize, allowed: fn(char) -> bool) -> bool {
    text.len() <= limit && text.starts_with(|c: char| c.is_ascii_alphanumeric()) && text.chars().all(allowed) && !text.contains("..")
}

/// Só nomes simples: nada de pastas ou `..` vindos da rede.
fn is_file_name(text: &str) -> bool {
    is_name(text, 100, |c| c.is_ascii_alphanumeric() || "._-".contains(c))
}

fn is_id(text: &str) -> bool {
    is_name(text, 60, |c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
}

/// Entradas inválidas, repetidas, de outro sistema ou de categoria desconhecida são puladas, não derrubam a lista.
fn decode(index: &[u8], source: &Source, extension: &str) -> Option<Vec<Entry>> {
    let mut index: Value = serde_json::from_slice(index).ok()?;
    let Value::Array(list) = index[source.list].take() else { return None };
    let mut seen = HashSet::new();
    let entries = list.into_iter().filter_map(|entry| serde_json::from_value::<Entry>(entry).ok());
    let entries = entries.filter(|e| {
        let safe = is_id(&e.id) && is_file_name(&e.file) && e.file.to_lowercase().ends_with(extension);
        let known = Version::parse(&e.version).is_some() && source.categories.contains(&e.category.as_str());
        safe && known && runs_here(e.platform.as_deref()) && seen.insert(e.id.clone())
    });
    let is_preview = |path: &String| path.strip_prefix("previews/").is_some_and(|name| is_file_name(name) && name.ends_with(".png"));
    Some(entries.map(|e| Entry { preview: e.preview.clone().filter(is_preview), ..e }).collect())
}

/// O que se lembra do que foi instalado.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Install {
    id: String,
    version: String,
    file: String,
    /// Do arquivo como foi instalado: diferente do atual, a pessoa mudou.
    sha256: String,
    /// A pessoa pediu para não avisar desta versão.
    #[serde(skip_serializing_if = "Option::is_none")]
    skipped_version: Option<String>,
}

fn installs(library: &Library) -> io::Result<Vec<Install>> {
    Ok(library.installs()?.into_iter().filter_map(|install| serde_json::from_value(install).ok()).collect())
}

fn save_installs(library: &Library, installs: &[Install]) -> io::Result<()> {
    let list: Vec<Value> = installs.iter().map(|install| serde_json::to_value(install).expect("só texto")).collect();
    library.set_installs(&list)
}

/// Veio da Galeria e está como foi instalado? Então quem receber um tema baixa de lá.
pub fn is_original(library: &Library, file: &str) -> bool {
    let Ok(data) = fs::read(library.folder.join(file)) else { return false };
    installs(library).is_ok_and(|all| all.iter().any(|i| i.file == file && i.sha256 == sha256(&data)))
}

fn sha256(data: &[u8]) -> String {
    Sha256::digest(data).iter().map(|byte| format!("{byte:02x}")).collect()
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize)]
pub struct Status {
    pub installed: bool,
    pub update: bool,
    /// O arquivo mudou desde a instalação.
    pub edited: bool,
    /// A versão instalada.
    version: Option<String>,
}

/// `hash`: do arquivo como está agora; nada quando ele foi apagado.
fn status(entry: &Entry, install: Option<&Install>, hash: Option<&str>) -> Status {
    let (Some(install), Some(hash)) = (install, hash) else { return Status::default() };
    let newer = Version::parse(&entry.version) > Version::parse(&install.version);
    Status {
        installed: true,
        update: newer && install.skipped_version.as_ref() != Some(&entry.version),
        edited: hash != install.sha256,
        version: Some(install.version.clone()),
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Problem {
    Fetch(FetchError),
    Status(u16),
    /// A lista veio num formato que esta versão não entende.
    List,
    /// O arquivo não compilou, e por quê.
    Broken(String),
    File(String),
    /// Não está na lista.
    Unknown,
}

impl From<io::Error> for Problem {
    fn from(error: io::Error) -> Self {
        Self::File(error.to_string())
    }
}

/// "Baixar todos": um de cada vez, só os que faltam.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Bulk {
    pub total: usize,
    pub installed: usize,
    /// Nomes dos que não deram certo.
    pub failed: Vec<String>,
    /// Por que parou antes do fim.
    pub stopped: Option<Problem>,
    pub cancelled: bool,
}

/// Uma entrada da lista e a situação dela neste computador.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Item {
    #[serde(flatten)]
    pub entry: Entry,
    pub status: Status,
    /// Nome do arquivo na pasta da pessoa.
    pub local: Option<String>,
    pub busy: bool,
}

/// O que a tela da galeria mostra.
#[derive(Clone, Debug, PartialEq)]
pub struct Shown {
    pub items: Vec<Item>,
    pub loading: bool,
    /// Hora em que a lista foi lida.
    pub fetched: Option<Seconds>,
    /// O último erro ao ler a lista (a guardada continua valendo).
    pub error: Option<Problem>,
    pub bulk: Option<Bulk>,
}

#[derive(Default)]
struct State {
    entries: Vec<Entry>,
    fetched: Option<Seconds>,
    loading: bool,
    error: Option<Problem>,
    busy: BTreeSet<String>,
    bulk: Option<Bulk>,
}

pub struct Gallery {
    source: Source,
    /// A última lista: a galeria abre sem rede com ela, e a data do arquivo é a da leitura.
    cache: PathBuf,
    /// Id e versão dos que vêm com o app: contam como instalados.
    bundled: BTreeMap<String, String>,
    state: Mutex<State>,
    /// Um registro de instalação por vez.
    records: Mutex<()>,
}

/// O arquivo serve? Se não, por quê.
pub type Check<'a> = &'a dyn Fn(&str, &str) -> Result<(), String>;

impl Gallery {
    pub fn new(source: Source, library: &Library, cache: PathBuf) -> Self {
        let entries = fs::read(&cache).ok().and_then(|index| decode(&index, &source, library.extension));
        let read = fs::metadata(&cache).and_then(|m| m.modified()).ok();
        let read = read.and_then(|time| time.duration_since(std::time::UNIX_EPOCH).ok()).map(|age| age.as_secs());
        let fetched = entries.as_ref().and(read);
        let state = State { entries: entries.unwrap_or_default(), fetched, ..State::default() };
        Self { source, cache, bundled: BTreeMap::new(), state: Mutex::new(state), records: Mutex::default() }
    }

    pub fn with_bundled(self, bundled: BTreeMap<String, String>) -> Self {
        Self { bundled, ..self }
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap()
    }

    fn url(&self, path: &str) -> String {
        format!("https://raw.githubusercontent.com/{REPOSITORY}/main/{}/{path}", self.source.folder)
    }

    /// Endereço da imagem de cada arquivo que veio da galeria. Sem o registro, nenhuma.
    pub fn previews(&self, library: &Library) -> BTreeMap<String, String> {
        let installs = installs(library).unwrap_or_default().into_iter();
        installs.filter_map(|i| Some((i.file, self.url(&self.find(&i.id)?.preview?)))).collect()
    }

    /// O código no GitHub.
    pub fn source_url(&self, id: &str) -> Option<String> {
        let file = self.find(id)?.file;
        Some(format!("https://github.com/{REPOSITORY}/blob/main/{}/{file}", self.source.folder))
    }

    fn find(&self, id: &str) -> Option<Entry> {
        self.state().entries.iter().find(|e| e.id == id).cloned()
    }

    pub fn fetched(&self) -> Option<Seconds> {
        self.state().fetched
    }

    pub fn show(&self, library: &Library, language: &str) -> io::Result<Shown> {
        let installs = installs(library)?;
        let state = self.state();
        let items = state.entries.iter().map(|entry| {
            let install = installs.iter().find(|i| i.id == entry.id);
            let hash = install.and_then(|i| fs::read(library.folder.join(&i.file)).ok()).map(|data| sha256(&data));
            let mut status = status(entry, install, hash.as_deref());
            if let Some(version) = self.bundled.get(&entry.id).filter(|_| !status.installed) {
                let update = Version::parse(&entry.version) > Version::parse(version);
                status = Status { installed: true, update, edited: false, version: Some(version.clone()) };
            }
            let local = install.filter(|_| hash.is_some()).map(|i| i.file.clone());
            let mut entry = entry.clone().translated(language);
            entry.preview = entry.preview.map(|path| self.url(&path));
            Item { status, local, busy: state.busy.contains(&entry.id), entry }
        });
        Ok(Shown {
            items: items.collect(),
            loading: state.loading,
            fetched: state.fetched,
            error: state.error.clone(),
            bulk: state.bulk.clone(),
        })
    }

    fn fetch(&self, http: &dyn Http, path: &str) -> Result<Vec<u8>, Problem> {
        let response = http.send(&Request::get(self.url(path)).header("Cache-Control", "no-cache")).map_err(Problem::Fetch)?;
        if (200..300).contains(&response.status) { Ok(response.body) } else { Err(Problem::Status(response.status)) }
    }

    /// Lê a lista. Com uma leitura em andamento, não faz nada.
    pub fn refresh(&self, http: &dyn Http, extension: &str) {
        if std::mem::replace(&mut self.state().loading, true) {
            return;
        }
        let read = self.fetch(http, "index.json").and_then(|index| {
            let entries = decode(&index, &self.source, extension).ok_or(Problem::List)?;
            write_atomically(&self.cache, &index)?;
            Ok(entries)
        });
        let mut state = self.state();
        state.loading = false;
        match read {
            Ok(entries) => (state.entries, state.fetched, state.error) = (entries, Some(now()), None),
            Err(problem) => state.error = Some(problem),
        }
    }

    /// Baixa, confere e grava. Já instalado, por cima do mesmo arquivo: ele continua nas telas, com as opções.
    pub fn install(&self, http: &dyn Http, library: &Library, id: &str, check: Check) -> Result<Entry, Problem> {
        let entry = self.find(id).ok_or(Problem::Unknown)?;
        if !self.state().busy.insert(entry.id.clone()) {
            return Ok(entry);
        }
        let done = self.fetch(http, &entry.file).and_then(|data| self.write(library, &entry, &data, check));
        self.state().busy.remove(&entry.id);
        done.map(|()| entry)
    }

    fn write(&self, library: &Library, entry: &Entry, data: &[u8], check: Check) -> Result<(), Problem> {
        let source = std::str::from_utf8(data).map_err(|error| Problem::Broken(error.to_string()))?;
        check(&entry.file, source).map_err(Problem::Broken)?;
        let _recording = self.records.lock().unwrap();
        let mut installs = installs(library)?;
        let known = installs.iter().find(|i| i.id == entry.id).map(|i| i.file.clone());
        let file = known.filter(|file| library.folder.join(file).exists()).unwrap_or_else(|| library.free_name(&entry.id));
        write_atomically(&library.folder.join(&file), data)?;
        installs.retain(|i| i.id != entry.id);
        installs.push(Install { id: entry.id.clone(), version: entry.version.clone(), file, sha256: sha256(data), skipped_version: None });
        Ok(save_installs(library, &installs)?)
    }

    /// Guarda uma cópia do arquivo que a pessoa mudou, com outro nome, antes de atualizar.
    pub fn keep_copy(&self, library: &Library, id: &str, name: impl Fn(&str) -> String) -> Result<(), Problem> {
        let install = installs(library)?.into_iter().find(|i| i.id == id).ok_or(Problem::Unknown)?;
        let source = fs::read_to_string(library.folder.join(&install.file))?;
        let title = manifest_name(&source).unwrap_or_else(|| base_name(&install.file).to_owned());
        let copy = library.free_name(&format!("{}-{}", base_name(&install.file), self.source.copy));
        Ok(write_atomically(&library.folder.join(copy), renamed(&source, &name(&title)).as_bytes())?)
    }

    /// O que a atualização automática pode instalar sozinha: versão nova de arquivo que a pessoa não mudou nem dispensou.
    pub fn automatic_updates(&self, library: &Library) -> io::Result<Vec<String>> {
        let items = self.show(library, "")?.items.into_iter();
        Ok(items.filter(|i| i.status.update && !i.status.edited).map(|i| i.entry.id).collect())
    }

    /// "Manter a minha e não avisar desta versão".
    pub fn skip(&self, library: &Library, id: &str) -> Result<(), Problem> {
        let version = self.find(id).ok_or(Problem::Unknown)?.version;
        let _recording = self.records.lock().unwrap();
        let mut installs = installs(library)?;
        installs.iter_mut().filter(|i| i.id == id).for_each(|i| i.skipped_version = Some(version.clone()));
        Ok(save_installs(library, &installs)?)
    }

    /// O arquivo foi apagado: outro com o mesmo nome não é mais da galeria.
    pub fn forget(&self, library: &Library, file: &str) -> io::Result<()> {
        let _recording = self.records.lock().unwrap();
        let mut installs = installs(library)?;
        installs.retain(|i| i.file != file);
        save_installs(library, &installs)
    }

    /// Instala os que faltam. Devolve nada se já havia um download desses em andamento.
    pub fn install_missing(&self, http: &dyn Http, library: &Library, check: Check) -> io::Result<Option<Bulk>> {
        let missing: Vec<Entry> = self.show(library, "")?.items.into_iter().filter(|i| !i.status.installed).map(|i| i.entry).collect();
        {
            let mut state = self.state();
            if state.bulk.is_some() {
                return Ok(None);
            }
            state.bulk = Some(Bulk { total: missing.len(), ..Bulk::default() });
        }
        for entry in missing {
            if self.state().bulk.as_ref().is_none_or(|bulk| bulk.cancelled) {
                break;
            }
            let result = self.install(http, library, &entry.id, check);
            let mut state = self.state();
            let Some(bulk) = &mut state.bulk else { break };
            match result {
                Ok(_) => bulk.installed += 1,
                // Sem conexão, os outros também falhariam, cada um depois de esperar.
                Err(problem @ Problem::Fetch(_)) => {
                    bulk.stopped = Some(problem);
                    break;
                }
                Err(_) => bulk.failed.push(entry.name),
            }
        }
        Ok(self.state().bulk.take())
    }

    /// O que está baixando termina; os seguintes não começam.
    pub fn cancel_missing(&self) {
        if let Some(bulk) = &mut self.state().bulk {
            bulk.cancelled = true;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::http::Response;
    use crate::testing::TempFolder;
    use serde_json::json;
    use std::collections::HashMap;

    /// Pelo último pedaço do endereço; o que falta responde 404.
    #[derive(Default)]
    struct Repository(Mutex<HashMap<String, String>>);

    impl Repository {
        fn put(&self, file: &str, text: impl ToString) {
            self.0.lock().unwrap().insert(file.into(), text.to_string());
        }
    }

    impl Http for Repository {
        fn send(&self, request: &Request) -> Result<Response, FetchError> {
            assert!(request.url.starts_with("https://raw.githubusercontent.com/FernandoWahl/deskweb/main/gallery/"));
            let files = self.0.lock().unwrap();
            if files.contains_key("sem rede") {
                return Err(FetchError::Offline);
            }
            let body = files.get(request.url.rsplit('/').next().unwrap());
            Ok(Response { status: if body.is_some() { 200 } else { 404 }, body: body.cloned().unwrap_or_default().into(), ..Response::default() })
        }
    }

    fn entry(id: &str, version: &str) -> Value {
        json!({
            "id": id, "name": id.to_uppercase(), "description": "", "category": "mac", "version": version,
            "file": format!("{id}.widget.vue"), "icon": "x", "size": [2, 1], "network": false
        })
    }

    fn with(mut entry: Value, key: &str, value: Value) -> Value {
        entry[key] = value;
        entry
    }

    fn index(entries: &[Value]) -> Value {
        json!({ "version": 1, "widgets": entries })
    }

    const OK: Check = &|_, _| Ok(());

    struct Fixture {
        _folder: TempFolder,
        library: Library,
        repository: Repository,
        gallery: Gallery,
    }

    impl Fixture {
        fn new(entries: &[Value]) -> Self {
            let folder = TempFolder::new();
            let library = Library::widgets(folder.path());
            let gallery = Gallery::new(WIDGETS, &library, folder.path().join("gallery-index.json"));
            let fixture = Self { _folder: folder, library, repository: Repository::default(), gallery };
            fixture.publish(entries);
            fixture
        }

        fn publish(&self, entries: &[Value]) {
            self.repository.put("index.json", index(entries));
            self.gallery.refresh(&self.repository, self.library.extension);
        }

        fn install(&self, id: &str) -> Result<Entry, Problem> {
            self.gallery.install(&self.repository, &self.library, id, OK)
        }

        fn status(&self, id: &str) -> Status {
            self.gallery.show(&self.library, "pt").unwrap().items.into_iter().find(|i| i.entry.id == id).unwrap().status
        }

        fn read(&self, file: &str) -> String {
            fs::read_to_string(self.library.folder.join(file)).unwrap()
        }
    }

    #[test]
    fn unsafe_and_unknown_entries_are_skipped() {
        let entries = [
            with(entry("bom", "1.0"), "preview", json!("previews/../x.png")),
            with(entry("fora", "1.0"), "file", json!("../fora.widget.vue")),
            with(entry("outro", "1.0"), "file", json!("outro.exe")),
            with(entry("nova", "1.0"), "category", json!("esportes")),
            with(entry("mac", "1.0"), "platform", json!("mac")),
            with(entry("traduzido", "1.0"), "localized", json!({ "en": { "name": "Translated" } })),
            with(entry("torto", "1.0"), "localized", json!({ "en": 3 })),
            entry("Maiúsculo", "1.0"),
            entry("versao", "x"),
            entry("bom", "2.0"),
            json!({ "id": "incompleto" }),
        ];
        let f = Fixture::new(&entries);
        let shown = f.gallery.show(&f.library, "en").unwrap();
        assert_eq!(shown.items.iter().map(|i| i.entry.name.as_str()).collect::<Vec<_>>(), ["BOM", "Translated", "TORTO"]);
        assert_eq!(shown.items[0].entry.preview, None);
        assert!(shown.fetched.is_some() && shown.error.is_none());
        f.repository.put("index.json", "nada");
        f.gallery.refresh(&f.repository, f.library.extension);
        let shown = f.gallery.show(&f.library, "pt").unwrap();
        assert_eq!((shown.error, shown.items.len(), shown.loading), (Some(Problem::List), 3, false));
        // Aberta de novo, sem rede, vale a lista guardada.
        let again = Gallery::new(WIDGETS, &f.library, f.gallery.cache.clone());
        assert_eq!((again.show(&f.library, "pt").unwrap().items.len(), again.fetched().is_some()), (3, true));
    }

    #[test]
    fn the_real_list_is_understood() {
        let folder = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../gallery");
        let text = fs::read(folder.join("index.json")).unwrap();
        let entries = decode(&text, &WIDGETS, ".widget.vue").unwrap();
        let all: Value = serde_json::from_slice(&text).unwrap();
        let here = all["widgets"].as_array().unwrap().iter().filter(|e| e["platform"] != "mac").count();
        assert_eq!(entries.len(), here);
        assert!(entries.iter().all(|e| e.preview.is_some() && e.localized.len() == 2));
    }

    #[test]
    fn installs_and_updates_the_same_file() {
        let f = Fixture::new(&[entry("a", "1.0")]);
        assert_eq!(f.install("a"), Err(Problem::Status(404)));
        assert_eq!(f.install("x"), Err(Problem::Unknown));
        f.repository.put("a.widget.vue", "um");
        // Um arquivo da pessoa com o mesmo nome não é tocado.
        fs::create_dir_all(&f.library.folder).unwrap();
        fs::write(f.library.folder.join("a.widget.vue"), "meu").unwrap();
        assert_eq!(f.status("a"), Status::default());
        f.install("a").unwrap();
        assert_eq!((f.read("a.widget.vue").as_str(), f.read("a-2.widget.vue").as_str()), ("meu", "um"));
        assert_eq!(f.status("a"), Status { installed: true, version: Some("1.0".into()), ..Status::default() });

        f.publish(&[entry("a", "1.10")]);
        assert!(f.status("a").update);
        f.gallery.skip(&f.library, "a").unwrap();
        assert!(!f.status("a").update);
        f.publish(&[entry("a", "2.0")]);
        assert!(f.status("a").update, "a dispensa vale só para aquela versão");
        f.repository.put("a.widget.vue", "dois");
        let refused = f.gallery.install(&f.repository, &f.library, "a", &|_, _| Err("linha 3".into()));
        assert_eq!((refused, f.read("a-2.widget.vue").as_str()), (Err(Problem::Broken("linha 3".into())), "um"));
        f.install("a").unwrap();
        assert_eq!((f.read("a-2.widget.vue").as_str(), f.status("a").update), ("dois", false));

        f.gallery.forget(&f.library, "a-2.widget.vue").unwrap();
        assert!(!f.status("a").installed);
    }

    #[test]
    fn what_comes_with_the_app_counts_as_installed() {
        let mut f = Fixture::new(&[entry("a", "1.1"), entry("b", "1.0"), entry("c", "1.0")]);
        f.gallery = f.gallery.with_bundled([("a", "1.0"), ("b", "1.0")].map(|(id, version)| (id.into(), version.into())).into());
        assert_eq!(f.status("a"), Status { installed: true, update: true, edited: false, version: Some("1.0".into()) });
        assert!(f.status("b").installed && !f.status("c").installed);
        assert_eq!(f.gallery.automatic_updates(&f.library).unwrap(), ["a"]);
        f.repository.put("a.widget.vue", "um");
        f.install("a").unwrap();
        assert!(f.gallery.automatic_updates(&f.library).unwrap().is_empty());
        // Mudado pela pessoa, a versão nova espera a escolha dela.
        fs::write(f.library.folder.join("a.widget.vue"), "meu").unwrap();
        f.publish(&[entry("a", "2.0")]);
        assert!(f.status("a").update && f.gallery.automatic_updates(&f.library).unwrap().is_empty());
    }

    #[test]
    fn the_real_wallpapers_are_understood() {
        let folder = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../wallpapers");
        let text = fs::read(folder.join("index.json")).unwrap();
        let entries = decode(&text, &WALLPAPERS, ".wallpaper.vue").unwrap();
        let all: Value = serde_json::from_slice(&text).unwrap();
        assert_eq!(entries.len(), all["wallpapers"].as_array().unwrap().len());
        assert!(entries.iter().any(|e| e.lock_screen) && entries.iter().all(|e| e.preview.is_some()));
    }

    #[test]
    fn an_edited_file_can_be_kept_as_a_copy() {
        let f = Fixture::new(&[entry("a", "1.0")]);
        f.repository.put("a.widget.vue", "um");
        f.install("a").unwrap();
        fs::write(f.library.folder.join("a.widget.vue"), r#"<widget>{ "name": "Hora" }</widget>"#).unwrap();
        assert!(f.status("a").edited);
        f.gallery.keep_copy(&f.library, "a", |name| format!("{name} (minha)")).unwrap();
        f.install("a").unwrap();
        assert_eq!(f.read("a-minha.widget.vue"), r#"<widget>{ "name": "Hora (minha)" }</widget>"#);
        assert_eq!((f.read("a.widget.vue").as_str(), f.status("a").edited), ("um", false));
    }

    #[test]
    fn downloads_what_is_missing_one_by_one() {
        let f = Fixture::new(&[entry("a", "1.0"), entry("b", "1.0"), entry("c", "1.0")]);
        f.repository.put("a.widget.vue", "a");
        f.install("a").unwrap();
        f.repository.put("c.widget.vue", "c");
        let bulk = f.gallery.install_missing(&f.repository, &f.library, OK).unwrap().unwrap();
        assert_eq!(bulk, Bulk { total: 2, installed: 1, failed: vec!["B".into()], ..Bulk::default() });
        f.repository.put("sem rede", "");
        let bulk = f.gallery.install_missing(&f.repository, &f.library, OK).unwrap().unwrap();
        assert_eq!((bulk.total, bulk.stopped), (1, Some(Problem::Fetch(FetchError::Offline))));
        assert!(f.gallery.show(&f.library, "pt").unwrap().bulk.is_none());
    }

    #[test]
    fn a_cancelled_download_stops_before_the_next() {
        let f = Fixture::new(&[entry("a", "1.0"), entry("b", "1.0")]);
        for file in ["a.widget.vue", "b.widget.vue"] {
            f.repository.put(file, "x");
        }
        let cancel = |_: &str, _: &str| {
            f.gallery.cancel_missing();
            Ok(())
        };
        let bulk = f.gallery.install_missing(&f.repository, &f.library, &cancel).unwrap().unwrap();
        assert_eq!((bulk.installed, bulk.cancelled), (1, true));
    }
}
