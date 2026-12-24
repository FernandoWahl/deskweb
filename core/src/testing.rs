//! Apoio aos testes: arquivos do contrato, comparação de JSON e pastas temporárias.

use serde_json::Value;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};

pub fn root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap().to_owned()
}

fn read(path: &str) -> Value {
    let text = std::fs::read(root().join("contract").join(path)).unwrap_or_else(|e| panic!("{path}: {e}"));
    serde_json::from_slice(&text).unwrap()
}

pub fn fixture(name: &str) -> Value {
    read(&format!("fixtures/{name}.json"))
}

pub fn cases(name: &str) -> Vec<Value> {
    read(&format!("cases/{name}.json")).as_array().unwrap().clone()
}

/// Todo número como f64: em JSON, 1 e 1.0 são o mesmo valor, mas o serde_json os distingue.
pub fn normalized(value: Value) -> Value {
    match value {
        Value::Number(n) => n.as_f64().into(),
        Value::Array(items) => items.into_iter().map(normalized).collect(),
        Value::Object(map) => map.into_iter().map(|(k, v)| (k, normalized(v))).collect(),
        other => other,
    }
}

/// Pasta só deste teste, apagada no fim.
pub struct TempFolder(PathBuf);

impl TempFolder {
    pub fn new() -> Self {
        static NEXT: AtomicU32 = AtomicU32::new(0);
        let n = NEXT.fetch_add(1, Ordering::Relaxed);
        let path = std::env::temp_dir().join(format!("deskweb-core-{}-{n}", std::process::id()));
        std::fs::create_dir_all(&path).unwrap();
        Self(path)
    }

    pub fn path(&self) -> &Path {
        &self.0
    }
}

impl Drop for TempFolder {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}
