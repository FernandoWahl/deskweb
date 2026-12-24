//! Compila `.widget.vue` e `.wallpaper.vue` com o mesmo JavaScript do Mac (`web/src/compiler`), num motor pequeno: a página não participa.

use crate::widgets::Sizes;
use rquickjs::{Context, Function, Object, Runtime};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;

/// O compilador do Vue é bem recursivo.
const STACK: usize = 16 * 1024 * 1024;

/// Configuração já validada pelo compilador, com as opções em lista, na ordem do arquivo.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Manifest {
    pub name: String,
    #[serde(default)]
    pub description: String,
    pub icon: String,
    pub size: Sizes,
    pub options: Vec<Value>,
    #[serde(default)]
    pub network: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub author: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub github: Option<String>,
    /// O que abre ao clicar no widget.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub open: Option<String>,
    /// "mac" ou "windows", quando só funciona em um deles.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
}

pub fn runs_here(platform: Option<&str>) -> bool {
    platform.is_none_or(|p| ["windows", "all"].contains(&p))
}

impl Manifest {
    pub fn defaults(&self) -> Map<String, Value> {
        self.options.iter().filter_map(|o| Some((o["key"].as_str()?.to_owned(), o["default"].clone()))).collect()
    }

    /// Todas as opções: o valor escolhido quando é do tipo certo, senão o padrão.
    pub fn resolve(&self, chosen: &Map<String, Value>) -> Map<String, Value> {
        let resolved = self.options.iter().filter_map(|option| {
            let key = option["key"].as_str()?;
            let value = chosen.get(key).and_then(|value| accept(option, value));
            Some((key.to_owned(), value.unwrap_or_else(|| option["default"].clone())))
        });
        resolved.collect()
    }
}

fn accept(option: &Value, value: &Value) -> Option<Value> {
    let valid = match option["type"].as_str()? {
        "toggle" => value.is_boolean(),
        "text" | "date" | "color" => value.is_string(),
        "choice" => option["choices"].as_array()?.iter().any(|c| c["value"] == *value),
        "number" => {
            let n = value.as_f64()?;
            let limit = |key: &str| option[key].as_f64();
            let limited = n.max(limit("min").unwrap_or(n)).min(limit("max").unwrap_or(n));
            return Some(if limited == n { value.clone() } else { json!(limited) });
        }
        _ => false,
    };
    valid.then(|| value.clone())
}

#[derive(Clone, Debug, PartialEq)]
pub struct Compiled {
    pub manifest: Manifest,
    /// Corpo de uma função `(Vue) => componente`.
    pub code: String,
    pub css: String,
}

impl Compiled {
    /// O que a página recebe para desenhar.
    pub fn definition(&self) -> Value {
        let Manifest { name, size, open, .. } = &self.manifest;
        let (min, max, defaults) = (size.min, size.max, self.manifest.defaults());
        json!({ "name": name, "code": self.code, "css": self.css, "min": min, "max": max, "defaults": defaults, "open": open })
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct CompileError {
    pub message: String,
    /// Linha no arquivo, quando dá para saber.
    pub line: Option<u32>,
}

impl CompileError {
    pub fn new(message: impl ToString) -> Self {
        Self { message: message.to_string(), line: None }
    }
}

/// O que o compilador devolve de um arquivo.
pub struct Parts<M> {
    pub manifest: M,
    pub code: String,
    pub css: String,
}

pub type Outcome<T> = Result<T, CompileError>;

#[derive(Deserialize)]
struct Output<M> {
    ok: bool,
    manifest: Option<M>,
    code: Option<String>,
    css: Option<String>,
    message: Option<String>,
    line: Option<u32>,
}

fn read_output<M: DeserializeOwned>(text: &str) -> Outcome<Parts<M>> {
    let output: Output<M> = serde_json::from_str(text).map_err(CompileError::new)?;
    match output {
        Output { ok: true, manifest: Some(manifest), code: Some(code), css, .. } => Ok(Parts { manifest, code, css: css.unwrap_or_default() }),
        Output { message, line, .. } => Err(CompileError { message: message.unwrap_or_default(), line }),
    }
}

/// Widgets, pelo nome do arquivo.
pub fn compile(script: &str, sources: &BTreeMap<String, String>) -> BTreeMap<String, Outcome<Compiled>> {
    let widget = |Parts { manifest, code, css }: Parts<Manifest>| Compiled { manifest, code, css };
    compile_with(script, "compile", sources).into_iter().map(|(file, outcome)| (file, outcome.map(widget))).collect()
}

/// Compila cada fonte com uma das funções do compilador, que carrega uma vez e libera a memória no fim.
pub fn compile_with<M: DeserializeOwned + Send>(script: &str, function: &str, sources: &BTreeMap<String, String>) -> BTreeMap<String, Outcome<Parts<M>>> {
    if sources.is_empty() {
        return BTreeMap::new();
    }
    let all_failed = |error: CompileError| -> BTreeMap<_, _> { sources.keys().map(|name| (name.clone(), Err(error.clone()))).collect() };
    let run = || run(script, function, sources).unwrap_or_else(|error| all_failed(CompileError::new(error)));
    std::thread::scope(|scope| {
        let thread = std::thread::Builder::new().stack_size(STACK).spawn_scoped(scope, run);
        match thread.map(|thread| thread.join()) {
            Ok(Ok(outcomes)) => outcomes,
            Ok(Err(_)) => all_failed(CompileError::new("o compilador parou")),
            Err(error) => all_failed(CompileError::new(error)),
        }
    })
}

fn run<M: DeserializeOwned>(script: &str, function: &str, sources: &BTreeMap<String, String>) -> rquickjs::Result<BTreeMap<String, Outcome<Parts<M>>>> {
    let runtime = Runtime::new()?;
    runtime.set_max_stack_size(STACK / 2);
    let context = Context::full(&runtime)?;
    context.with(|js| {
        // O compilador do Vue pode avisar no console.
        js.eval::<(), _>("var console = { log() {}, info() {}, warn() {}, error() {}, debug() {} }")?;
        js.eval::<(), _>(script)?;
        let compile: Function = js.globals().get::<_, Object>("DeskWidgetCompiler")?.get(function)?;
        let one = |(name, source): (&String, &String)| {
            let outcome = match compile.call::<_, String>((source.as_str(), name.as_str())) {
                Ok(text) => read_output(&text),
                Err(_) => Err(CompileError::new(format!("{:?}", js.catch()))),
            };
            (name.clone(), outcome)
        };
        Ok(sources.iter().map(one).collect())
    })
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::testing::root;

    /// O compilador de verdade, gerado por `prepare-ui.mjs`.
    pub fn script() -> String {
        std::fs::read_to_string(root().join("desktop/ui/widget-compiler.js")).expect("rode scripts/build-desktop.sh antes")
    }

    #[test]
    fn compiles_a_real_widget_and_reports_the_line_of_an_error() {
        let real = std::fs::read_to_string(root().join("gallery/disco.widget.vue")).unwrap();
        let bad = "<widget>{ \"name\": \"x\" }</widget>\n<template><p></template>".to_owned();
        let outcomes = compile(&script(), &BTreeMap::from([("disco".into(), real), ("ruim".into(), bad)]));
        let disk = outcomes["disco"].as_ref().unwrap();
        assert_eq!(disk.manifest.size.max.w.signum(), 1);
        let definition = disk.definition();
        assert!(definition["code"].as_str().unwrap().contains("return"));
        assert_eq!(definition["defaults"].as_object().unwrap().len(), disk.manifest.options.len());
        assert_eq!(outcomes["ruim"].as_ref().unwrap_err().line, Some(2));
        assert!(compile("não é js", &BTreeMap::from([("a".into(), String::new())]))["a"].is_err());
    }

    #[test]
    fn resolve_keeps_only_values_of_the_right_type() {
        let size = json!({ "w": 1, "h": 1 });
        let manifest: Manifest = serde_json::from_value(json!({ "name": "x", "icon": "a", "size": { "default": size, "min": size, "max": size },
            "options": [
                { "key": "n", "type": "number", "default": 5, "min": 1, "max": 10 }, { "key": "t", "type": "toggle", "default": true },
                { "key": "c", "type": "choice", "default": "a", "choices": [{ "value": "a" }, { "value": "b" }] }] })).unwrap();
        let resolve = |chosen: Value| Value::Object(manifest.resolve(chosen.as_object().unwrap()));
        assert_eq!(resolve(json!({ "n": 50, "t": 1, "c": "z", "outro": 1 })), json!({ "n": 10.0, "t": true, "c": "a" }));
        assert_eq!(resolve(json!({ "n": 7, "t": false, "c": "b" })), json!({ "n": 7, "t": false, "c": "b" }));
        assert!(runs_here(None) && runs_here(Some("windows")) && !runs_here(Some("mac")));
    }
}
