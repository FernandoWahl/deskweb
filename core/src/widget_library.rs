//! Biblioteca de widgets (WidgetLibrary.swift): lê e compila os arquivos da pasta e cria, importa e troca o nome deles.

use crate::desk_shortcut;
use crate::library::Library;
use crate::settings::write_atomically;
use crate::widget_compiler::{CompileError, Compiled, Outcome, compile, runs_here};
use crate::widgets::Sizes;
use serde_json::Value;
use std::collections::{BTreeMap, HashMap};
use std::sync::{Arc, Mutex, RwLock, RwLockReadGuard};
use std::time::SystemTime;
use std::{fs, io};
use unicode_normalization::UnicodeNormalization;

/// Nome interno dos widgets de arquivo: `user:<arquivo>`.
pub const PREFIX: &str = "user:";
const NAME_LIMIT: usize = 40;

#[derive(Clone, Debug, PartialEq)]
pub struct Widget {
    /// `user:<arquivo>` (sem `.widget.vue`)
    pub id: String,
    /// Nome do arquivo na pasta.
    pub file: String,
    pub result: Result<Arc<Compiled>, CompileError>,
}

impl Widget {
    fn new(file: &str, outcome: Outcome) -> Self {
        let result = match outcome {
            // Fica com o aviso no lugar, em vez de mostrar dados que não existem aqui.
            Ok(compiled) if !runs_here(compiled.manifest.platform.as_deref()) => Err(CompileError::new(MAC_ONLY)),
            outcome => outcome.map(Arc::new),
        };
        Self { id: format!("{PREFIX}{}", base_name(file)), file: file.to_owned(), result }
    }

    /// Com erro, o nome do arquivo.
    pub fn title(&self) -> &str {
        self.result.as_ref().map_or(base_name(&self.file), |c| &c.manifest.name)
    }
}

pub const MAC_ONLY: &str = "Este widget só funciona no Mac";

/// Muda quando o arquivo muda.
type Stamp = (Option<SystemTime>, u64);

/// Os widgets da pasta, já compilados. Só recompila o que mudou, e sem prender quem está lendo.
pub struct Shelf {
    pub library: Library,
    script: &'static str,
    shelved: RwLock<Shelved>,
    /// Uma leitura da pasta por vez.
    reading: Mutex<()>,
}

#[derive(Clone, Default)]
struct Shelved {
    stamps: HashMap<String, Stamp>,
    widgets: Vec<Widget>,
    loaded: bool,
}

impl Shelf {
    pub fn new(library: Library, script: &'static str) -> Self {
        Self { library, script, shelved: RwLock::default(), reading: Mutex::default() }
    }

    fn read(&self) -> RwLockReadGuard<'_, Shelved> {
        self.shelved.read().unwrap()
    }

    /// Já leu a pasta uma vez.
    pub fn is_loaded(&self) -> bool {
        self.read().loaded
    }

    /// Em ordem alfabética.
    pub fn widgets(&self) -> Vec<Widget> {
        self.read().widgets.clone()
    }

    pub fn find(&self, id: &str) -> Option<Widget> {
        self.read().widgets.iter().find(|w| w.id == id).cloned()
    }

    /// Tamanhos aceitos por cada widget que compilou e pelos atalhos.
    pub fn sizes(&self) -> HashMap<String, Sizes> {
        let compiled = |w: &Widget| Some((w.id.clone(), w.result.as_ref().ok()?.manifest.size));
        let shortcuts = desk_shortcut::Kind::ALL.map(|kind| (kind.widget().to_owned(), desk_shortcut::SIZES));
        self.read().widgets.iter().filter_map(compiled).chain(shortcuts).collect()
    }

    /// Relê a pasta. Devolve se algo mudou.
    pub fn reload(&self) -> io::Result<bool> {
        let _reading = self.reading.lock().unwrap();
        let mut stamps = HashMap::new();
        for name in self.library.names()? {
            let about = fs::metadata(self.library.folder.join(&name))?;
            stamps.insert(name, (about.modified().ok(), about.len()));
        }
        let before = self.read().clone();
        if before.loaded && stamps == before.stamps {
            return Ok(false);
        }
        let mut kept: BTreeMap<String, Widget> = before.widgets.into_iter().map(|w| (w.file.clone(), w)).collect();
        kept.retain(|file, _| stamps.get(file).is_some_and(|stamp| before.stamps.get(file) == Some(stamp)));
        let mut sources = BTreeMap::new();
        for file in stamps.keys() {
            if kept.contains_key(file) {
                continue;
            }
            match fs::read_to_string(self.library.folder.join(file)) {
                Ok(source) => _ = sources.insert(file.clone(), source),
                Err(error) => _ = kept.insert(file.clone(), Widget::new(file, Err(CompileError::new(error)))),
            }
        }
        let compiled = compile(self.script, &sources).into_iter();
        kept.extend(compiled.map(|(file, outcome)| (file.clone(), Widget::new(&file, outcome))));
        let mut widgets: Vec<_> = kept.into_values().collect();
        widgets.sort_by_key(|w| w.title().to_lowercase());
        *self.shelved.write().unwrap() = Shelved { stamps, widgets, loaded: true };
        Ok(true)
    }

    /// Compila sem gravar, para mostrar antes de importar ou instalar.
    pub fn inspect(&self, file: &str, source: &str) -> Widget {
        let outcome = compile(self.script, &BTreeMap::from([(file.to_owned(), source.to_owned())])).remove(file);
        Widget::new(file, outcome.unwrap_or_else(|| Err(CompileError::new(file))))
    }

    /// Grava mesmo com erro, para quem escreveu corrigir. Devolve o widget já relido.
    pub fn write(&self, file: &str, source: &[u8]) -> io::Result<Widget> {
        write_atomically(&self.library.folder.join(file), source)?;
        self.reload()?;
        let saved = self.read().widgets.iter().find(|w| w.file == file).cloned();
        saved.ok_or_else(|| io::ErrorKind::NotFound.into())
    }

    /// `<slug>.widget.vue`, ou `<slug>-2`, `-3`… se já existir.
    pub fn free_name(&self, name: &str) -> String {
        let slug = slug(name);
        let file = |suffix: String| format!("{slug}{suffix}{}", self.library.extension);
        let mut candidates = std::iter::once(file(String::new())).chain((2..).map(|n| file(format!("-{n}"))));
        candidates.find(|f| !self.library.folder.join(f).exists()).expect("sempre há um número livre")
    }
}

/// "Viagem para Lisboa!" → "viagem-para-lisboa"
pub fn slug(text: &str) -> String {
    let plain = text.nfd().filter(|c| !unicode_normalization::char::is_combining_mark(*c)).collect::<String>().to_lowercase();
    let words: Vec<&str> = plain.split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty()).collect();
    let slug: String = words.join("-").chars().take(60).collect();
    if slug.is_empty() { "widget".into() } else { slug }
}

/// Nome do arquivo sem `.widget.vue` (ou `.vue`).
pub fn base_name(file: &str) -> &str {
    let without = |suffix: &str| {
        let start = file.len().checked_sub(suffix.len())?;
        file.get(start..)?.eq_ignore_ascii_case(suffix).then(|| &file[..start])
    };
    without(".widget.vue").or_else(|| without(".vue")).unwrap_or(file)
}

/// O texto do bloco `<widget>` e onde ele começa.
fn block(source: &str) -> Option<(usize, &str)> {
    let start = source.find("<widget>")? + "<widget>".len();
    let length = source[start..].find("</widget>")?;
    Some((start, &source[start..start + length]))
}

/// Nome do bloco `<widget>` de um código.
pub fn manifest_name(source: &str) -> Option<String> {
    let manifest: Value = serde_json::from_str(block(source)?.1).ok()?;
    manifest["name"].as_str().map(str::to_owned)
}

/// Troca o primeiro `"name": "…"` do bloco `<widget>`. Sem um nome para trocar, o código fica como está.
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
        let shelf = Shelf::new(Library::widgets(folder.path()), script().leak());
        assert!(shelf.reload().unwrap(), "a primeira leitura sempre conta");
        assert!(!shelf.reload().unwrap());
        shelf.write("b.widget.vue", source("\"name\": \"Zebra\"").as_bytes()).unwrap();
        shelf.write("so-mac.widget.vue", source("\"name\": \"Mac\", \"platform\": \"mac\"").as_bytes()).unwrap();
        let bad = shelf.write("ruim.widget.vue", b"nada").unwrap();
        assert!(bad.result.is_err());
        assert_eq!(shelf.widgets().iter().map(Widget::title).collect::<Vec<_>>(), ["ruim", "so-mac", "Zebra"]);
        assert_eq!(shelf.find("user:so-mac").unwrap().result.as_ref().unwrap_err().message, MAC_ONLY);
        assert_eq!(shelf.sizes().len(), 1 + 3, "e os três tipos de atalho");
        assert!(shelf.find("user:x").is_none());
        assert_eq!(shelf.free_name("B"), "b-2.widget.vue");
        fs::remove_file(shelf.library.folder.join("b.widget.vue")).unwrap();
        assert!(shelf.reload().unwrap());
        assert_eq!(shelf.widgets().len(), 2);
    }

    #[test]
    fn names_become_files_and_the_block_is_renamed() {
        assert_eq!(slug("Viagem para São João!"), "viagem-para-sao-joao");
        assert_eq!(slug("!!!"), "widget");
        assert_eq!((base_name("A.Widget.VUE"), base_name("a.vue"), base_name("ação")), ("A", "a", "ação"));
        let original = source(r#""icon": "a", "name" : "diz \"oi\"", "options": { "name": {} }"#);
        let changed = renamed(&original, "  Novo \"nome\"  ");
        assert_eq!(manifest_name(&changed).as_deref(), Some("Novo \"nome\""));
        assert_eq!(changed.replace(r#""Novo \"nome\"""#, r#""diz \"oi\"""#), original);
        assert_eq!(renamed("sem bloco", "x"), "sem bloco");
    }
}
