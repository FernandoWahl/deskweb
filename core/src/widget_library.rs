//! Biblioteca de widgets e de papéis de parede (WidgetLibrary.swift, WallpaperLibrary.swift): lê e compila os arquivos da
//! pasta e cria, importa e troca o nome deles.

use crate::desk_shortcut;
use crate::library::{Library, base_name};
use crate::settings::write_atomically;
use crate::widget_compiler::{CompileError, Compiled, Outcome, compile, runs_here};
use crate::widgets::Sizes;
use serde_json::Value;
use std::collections::{BTreeMap, HashMap};
use std::sync::{Arc, Mutex, RwLock, RwLockReadGuard};
use std::time::SystemTime;
use std::{fs, io};

/// Nome interno dos widgets de arquivo: `user:<arquivo>`.
pub const PREFIX: &str = "user:";
const NAME_LIMIT: usize = 40;

/// Um arquivo da pasta, compilado ou com o erro.
#[derive(Debug, PartialEq)]
pub struct Item<C> {
    pub id: String,
    /// Nome do arquivo na pasta.
    pub file: String,
    pub result: Result<Arc<C>, CompileError>,
}

pub type Widget = Item<Compiled>;

impl<C> Clone for Item<C> {
    fn clone(&self) -> Self {
        Self { id: self.id.clone(), file: self.file.clone(), result: self.result.clone() }
    }
}

/// O que se guarda numa pasta: um widget ou um papel de parede já compilado.
pub trait Content: Sized {
    /// Vem antes do nome do arquivo no id.
    const PREFIX: &str;
    fn name(&self) -> &str;
}

impl Content for Compiled {
    const PREFIX: &str = PREFIX;

    fn name(&self) -> &str {
        &self.manifest.name
    }
}

impl<C: Content> Item<C> {
    fn new(file: &str, outcome: Outcome<C>) -> Self {
        Self { id: format!("{}{}", C::PREFIX, base_name(file)), file: file.to_owned(), result: outcome.map(Arc::new) }
    }

    /// Com erro, o nome do arquivo.
    pub fn title(&self) -> &str {
        self.result.as_ref().map_or(base_name(&self.file), |c| c.name())
    }
}

pub const MAC_ONLY: &str = "Este widget só funciona no Mac";

/// Muda quando o arquivo muda.
type Stamp = (Option<SystemTime>, u64);

/// Código de cada arquivo, pelo nome dele.
pub type Sources = BTreeMap<String, String>;
type Compiler<C> = Box<dyn Fn(&Sources) -> BTreeMap<String, Outcome<C>> + Send + Sync>;

/// Os arquivos da pasta, já compilados. Só recompila o que mudou, e sem prender quem está lendo.
pub struct Shelf<C = Compiled> {
    pub library: Library,
    compile: Compiler<C>,
    shelved: RwLock<Shelved<C>>,
    /// Uma leitura da pasta por vez.
    reading: Mutex<()>,
}

struct Shelved<C> {
    stamps: HashMap<String, Stamp>,
    items: Vec<Item<C>>,
    loaded: bool,
}

impl Shelf {
    pub fn widgets(library: Library, script: &'static str) -> Self {
        // Fica com o aviso no lugar, em vez de mostrar dados que não existem aqui.
        let runs = |widget: Compiled| if runs_here(widget.manifest.platform.as_deref()) { Ok(widget) } else { Err(CompileError::new(MAC_ONLY)) };
        Self::new(library, move |sources| compile(script, sources).into_iter().map(|(file, outcome)| (file, outcome.and_then(runs))).collect())
    }

    /// Tamanhos aceitos por cada widget que compilou e pelos atalhos.
    pub fn sizes(&self) -> HashMap<String, Sizes> {
        let compiled = |w: &Widget| Some((w.id.clone(), w.result.as_ref().ok()?.manifest.size));
        let shortcuts = desk_shortcut::Kind::ALL.map(|kind| (kind.widget().to_owned(), desk_shortcut::SIZES));
        self.read().items.iter().filter_map(compiled).chain(shortcuts).collect()
    }
}

impl<C: Content> Shelf<C> {
    pub fn new(library: Library, compile: impl Fn(&Sources) -> BTreeMap<String, Outcome<C>> + Send + Sync + 'static) -> Self {
        let empty = Shelved { stamps: HashMap::new(), items: Vec::new(), loaded: false };
        Self { library, compile: Box::new(compile), shelved: RwLock::new(empty), reading: Mutex::default() }
    }

    fn read(&self) -> RwLockReadGuard<'_, Shelved<C>> {
        self.shelved.read().unwrap()
    }

    /// Já leu a pasta uma vez.
    pub fn is_loaded(&self) -> bool {
        self.read().loaded
    }

    /// Em ordem alfabética.
    pub fn items(&self) -> Vec<Item<C>> {
        self.read().items.clone()
    }

    pub fn find(&self, id: &str) -> Option<Item<C>> {
        self.read().items.iter().find(|w| w.id == id).cloned()
    }

    /// Relê a pasta. Devolve se algo mudou.
    pub fn reload(&self) -> io::Result<bool> {
        let _reading = self.reading.lock().unwrap();
        let mut stamps = HashMap::new();
        for name in self.library.names()? {
            let about = fs::metadata(self.library.folder.join(&name))?;
            stamps.insert(name, (about.modified().ok(), about.len()));
        }
        let mut kept: BTreeMap<String, Item<C>> = {
            let before = self.read();
            if before.loaded && stamps == before.stamps {
                return Ok(false);
            }
            let same = before.items.iter().filter(|w| stamps.get(&w.file) == before.stamps.get(&w.file));
            same.map(|w| (w.file.clone(), w.clone())).collect()
        };
        let mut sources = BTreeMap::new();
        for file in stamps.keys() {
            if kept.contains_key(file) {
                continue;
            }
            match fs::read_to_string(self.library.folder.join(file)) {
                Ok(source) => _ = sources.insert(file.clone(), source),
                Err(error) => _ = kept.insert(file.clone(), Item::new(file, Err(CompileError::new(error)))),
            }
        }
        let compiled = (self.compile)(&sources).into_iter();
        kept.extend(compiled.map(|(file, outcome)| (file.clone(), Item::new(&file, outcome))));
        let mut items: Vec<_> = kept.into_values().collect();
        items.sort_by_key(|w| w.title().to_lowercase());
        *self.shelved.write().unwrap() = Shelved { stamps, items, loaded: true };
        Ok(true)
    }

    /// Compila sem gravar, para mostrar antes de importar ou instalar.
    pub fn inspect(&self, file: &str, source: &str) -> Item<C> {
        let outcome = (self.compile)(&BTreeMap::from([(file.to_owned(), source.to_owned())])).remove(file);
        Item::new(file, outcome.unwrap_or_else(|| Err(CompileError::new(file))))
    }

    /// Grava mesmo com erro, para quem escreveu corrigir. Devolve o widget já relido.
    pub fn write(&self, file: &str, source: &[u8]) -> io::Result<Item<C>> {
        write_atomically(&self.library.folder.join(file), source)?;
        self.reload()?;
        let saved = self.read().items.iter().find(|w| w.file == file).cloned();
        saved.ok_or_else(|| io::ErrorKind::NotFound.into())
    }
}

/// O texto do bloco `<widget>` ou `<wallpaper>` e onde ele começa.
fn block(source: &str) -> Option<(usize, &str)> {
    let find = |open: &str, close: &str| {
        let start = source.find(open)? + open.len();
        let length = source[start..].find(close)?;
        Some((start, &source[start..start + length]))
    };
    find("<widget>", "</widget>").or_else(|| find("<wallpaper>", "</wallpaper>"))
}

/// Nome no bloco `<widget>` ou `<wallpaper>` de um código.
pub fn manifest_name(source: &str) -> Option<String> {
    let manifest: Value = serde_json::from_str(block(source)?.1).ok()?;
    manifest["name"].as_str().map(str::to_owned)
}

/// Troca o primeiro `"name": "…"` do bloco. Sem um nome para trocar, o código fica como está.
pub fn renamed(source: &str, name: &str) -> String {
    let name: String = name.trim().chars().take(NAME_LIMIT).collect();
    let place = || {
        let (start, text) = block(source)?;
        let key = text.find("\"name\"")? + "\"name\"".len();
        let value = key + text[key..].find('"')?;
        // Só dois-pontos e espaço entre a chave e o valor.
        text[key..value].trim().eq(":").then_some(())?;
        let mut escaped = false;
        let end = text[value + 1..].find(|c| {
            let closes = c == '"' && !escaped;
            escaped = c == '\\' && !escaped;
            closes
        })?;
        Some((start + value, start + value + end + 2))
    };
    match place() {
        Some((from, to)) => format!("{}{}{}", &source[..from], Value::from(name), &source[to..]),
        None => source.to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::TempFolder;
    use crate::widget_compiler::tests::script;

    fn source(manifest: &str) -> String {
        format!("<widget>{{ {manifest} }}</widget>\n<template><p>oi</p></template>")
    }

    #[test]
    fn follows_the_folder_and_keeps_what_did_not_change() {
        let folder = TempFolder::new();
        let shelf = Shelf::widgets(Library::widgets(folder.path()), script().leak());
        assert!(shelf.reload().unwrap(), "a primeira leitura sempre conta");
        assert!(!shelf.reload().unwrap());
        shelf.write("b.widget.vue", source("\"name\": \"Zebra\"").as_bytes()).unwrap();
        shelf.write("so-mac.widget.vue", source("\"name\": \"Mac\", \"platform\": \"mac\"").as_bytes()).unwrap();
        let bad = shelf.write("ruim.widget.vue", b"nada").unwrap();
        assert!(bad.result.is_err());
        assert_eq!(shelf.items().iter().map(Widget::title).collect::<Vec<_>>(), ["ruim", "so-mac", "Zebra"]);
        assert_eq!(shelf.find("user:so-mac").unwrap().result.as_ref().unwrap_err().message, MAC_ONLY);
        assert_eq!(shelf.sizes().len(), 1 + 3, "e os três tipos de atalho");
        assert!(shelf.find("user:x").is_none());
        assert_eq!(shelf.library.free_name("B"), "b-2.widget.vue");
        fs::remove_file(shelf.library.folder.join("b.widget.vue")).unwrap();
        assert!(shelf.reload().unwrap());
        assert_eq!(shelf.items().len(), 2);
    }

    #[test]
    fn the_block_is_renamed() {
        let original = source(r#""icon": "a", "name" : "diz \"oi\"", "options": { "name": {} }"#);
        let changed = renamed(&original, "  Novo \"nome\"  ");
        assert_eq!(manifest_name(&changed).as_deref(), Some("Novo \"nome\""));
        assert_eq!(changed.replace(r#""Novo \"nome\"""#, r#""diz \"oi\"""#), original);
        assert_eq!(renamed("sem bloco", "x"), "sem bloco");
    }
}
