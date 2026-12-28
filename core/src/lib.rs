//! Núcleo do DeskWeb para Windows. Não conhece janela nem WebView: recebe do app o que é nativo (`Platform`)
//! e devolve o contexto que as páginas leem em `window.deskweb` (contract/README.md).

pub mod agent_hooks;
pub mod accounts;
pub mod agenda;
pub mod agents;
pub mod auto_backup;
pub mod backup;
pub mod catalog;
pub mod cities;
pub mod context;
pub mod docker;
pub mod desk_notes;
pub mod desk_shortcut;
pub mod energy;
pub mod format;
pub mod gallery;
pub mod http;
pub mod ics;
pub mod inbox;
pub mod library;
pub mod location;
pub mod local_api;
pub mod links;
pub mod local_http;
pub mod lock_screen;
pub mod mcp;
pub mod media_files;
pub mod metrics;
pub mod now_playing;
pub mod ntfy;
pub mod ntfy_feed;
pub mod open_meteo;
pub mod platform;
pub mod profile_automation;
pub mod profile_feed;
pub mod profiles;
pub mod query;
pub mod satellite;
pub mod settings;
pub mod theme;
pub mod time;
pub mod updates;
pub mod url_input;
pub mod weather;
pub mod widget_compiler;
pub mod widget_library;
pub mod widgets;

#[cfg(test)]
mod testing;
