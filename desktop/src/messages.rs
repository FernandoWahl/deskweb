//! O que a página padrão pede ao app (`PageMessage` em Widgets.swift). Páginas por URL não têm este canal.

use crate::engine::Engine;
use crate::log::Log;
use crate::{interaction, media, native};
use deskweb_core::now_playing::Command;
use serde_json::Value;
use std::sync::Arc;
use tauri::{AppHandle, Url, WebviewWindow};

#[derive(Debug, PartialEq)]
enum Message {
    /// Botão da tela de boas-vindas.
    OpenWallpaperGallery,
    /// `deskweb.open(url)`
    Open(Url),
    /// `deskweb.openApp(programa)`: a sessão de um agente leva à janela em que ele roda.
    OpenApp(String),
    /// `deskweb.media(ação, posição)`
    Media(Command),
}

impl Message {
    /// Qualquer outra coisa é ignorada.
    fn parse(body: &Value) -> Option<Self> {
        Some(match body["type"].as_str()? {
            "openWallpaperGallery" => Self::OpenWallpaperGallery,
            "open" => Self::Open(Url::parse(body["url"].as_str()?).ok()?),
            "openApp" => Self::OpenApp(body["id"].as_str().filter(|id| !id.is_empty())?.to_owned()),
            "media" => Self::Media(Command::parse(body["action"].as_str()?, &body["position"])?),
            _ => return None,
        })
    }
}

pub struct Desk {
    pub app: AppHandle,
    pub engine: Arc<Engine>,
    pub log: Arc<Log>,
}

impl Desk {
    fn receive(&self, body: &Value) {
        match Message::parse(body) {
            Some(Message::OpenWallpaperGallery) => crate::settings_window::open(&self.app),
            Some(Message::Open(url)) => interaction::open_externally(&url),
            Some(Message::OpenApp(program)) => _ = native::bring_to_front(&program),
            Some(Message::Media(command)) if self.engine.wants_now_playing() => media::send(command, Arc::clone(&self.log)),
            Some(Message::Media(_)) | None => {}
        }
    }
}

/// `bridge.js` manda o texto de `{ deskweb: mensagem }`. Um objeto não chegaria: o Tauri usa o mesmo canal, só entende
/// texto, e o erro dele impede os outros de receber.
#[cfg(windows)]
pub fn install(window: &WebviewWindow, desk: Desk) -> tauri::Result<()> {
    use webview2_com::{WebMessageReceivedEventHandler, take_pwstr};
    use windows::core::PWSTR;

    window.with_webview(move |webview| {
        let handler = WebMessageReceivedEventHandler::create(Box::new(move |_, event| {
            let Some(event) = event else { return Ok(()) };
            let (mut source, mut text) = (PWSTR::null(), PWSTR::null());
            unsafe {
                event.Source(&mut source)?;
                event.TryGetWebMessageAsString(&mut text)?;
            }
            let from_app = Url::parse(&take_pwstr(source)).is_ok_and(|url| interaction::is_app_page(&url));
            let message: Value = serde_json::from_str(&take_pwstr(text)).unwrap_or_default();
            if from_app && message["deskweb"].is_object() {
                desk.receive(&message["deskweb"]);
            }
            Ok(())
        }));
        // Só falha com o WebView2 já fechado.
        let _ = unsafe { webview.controller().CoreWebView2().and_then(|core| core.add_WebMessageReceived(&handler, &mut 0)) };
    })
}

#[cfg(not(windows))]
pub fn install(_: &WebviewWindow, desk: Desk) -> tauri::Result<()> {
    desk.receive(&Value::Null);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn reads_known_messages_and_ignores_the_rest() {
        assert_eq!(Message::parse(&json!({ "type": "openWallpaperGallery" })), Some(Message::OpenWallpaperGallery));
        assert_eq!(Message::parse(&json!({ "type": "media", "action": "seek", "position": 3 })), Some(Message::Media(Command::Seek(3.0))));
        assert!(matches!(Message::parse(&json!({ "type": "open", "url": "https://a.com" })), Some(Message::Open(_))));
        for bad in [json!(null), json!({}), json!({ "type": "open", "url": "sem esquema" }), json!({ "type": "media", "action": "x" })] {
            assert_eq!(Message::parse(&bad), None);
        }
    }
}
