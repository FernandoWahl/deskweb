//! Scripts que levam os dados do núcleo para a página.

use deskweb_core::metrics::Snapshot;
use serde_json::Value;

const BRIDGE: &str = include_str!("bridge.js");

/// Script injetado antes da página.
pub fn install(context: &Value, system: &Snapshot) -> serde_json::Result<String> {
    let system = serde_json::to_string(system)?;
    // O contexto entra por último: ele traz código e textos que não podem ser trocados de novo.
    Ok(BRIDGE
        .replacen("__VERSION__", env!("CARGO_PKG_VERSION"), 1)
        .replacen("__SYSTEM__", &system, 1)
        .replacen("__CONTEXT__", &context.to_string(), 1))
}

/// Atualiza o contexto de uma página já aberta.
pub fn update(context: &Value) -> String {
    format!("window.deskweb && window.deskweb.__update({context});")
}

/// Resposta de `deskweb.fetch`: `{ call, reply }`.
pub fn answer(reply: &Value) -> String {
    format!("window.deskweb && window.deskweb.__answer({reply});")
}

/// Para ou retoma as animações.
pub fn pause(on: bool) -> String {
    format!("window.deskweb && window.deskweb.__pause({on});")
}

/// Atualiza só as métricas.
pub fn system(snapshot: &Snapshot) -> serde_json::Result<String> {
    Ok(format!("window.deskweb && window.deskweb.__system({});", serde_json::to_string(snapshot)?))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn install_fills_every_marker_and_keeps_the_context_intact() {
        let script = install(&json!({ "name": "__SYSTEM__ __VERSION__" }), &Snapshot::default()).unwrap();
        assert!(script.contains(r#"{"name":"__SYSTEM__ __VERSION__"}"#));
        assert!(!script.contains("__CONTEXT__"));
        assert!(script.contains(concat!("version: '", env!("CARGO_PKG_VERSION"), "'")));
    }
}
