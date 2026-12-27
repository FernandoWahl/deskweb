//! O que a página padrão pede ao app (`PageMessage` em Widgets.swift). Páginas por URL não têm este canal.

use crate::accounts::Accounts;
use crate::engine::Engine;
use crate::log::Log;
use crate::{bridge, desk_menu, media, native, settings_window};
use deskweb_core::links;
use deskweb_core::now_playing::Command;
use deskweb_core::profile_feed::Command as ProfileCommand;
use serde_json::{Value, json};
use std::sync::Arc;
#[cfg(windows)]
use tauri::Url;
use tauri::{AppHandle, Manager, WebviewWindow};

#[derive(Debug, PartialEq)]
enum Message {
    /// Botão da tela de boas-vindas.
    OpenWallpaperGallery,
    /// `deskweb.open(url)`, já no equivalente do Windows.
    Open(String),
    /// `deskweb.openApp(programa)`: a sessão de um agente leva à janela em que ele roda.
    OpenApp(String),
    /// `deskweb.media(ação, posição)`
    Media(Command),
    /// `deskweb.profile(ação, { id, where, widget })`
    Profile(ProfileCommand),
    /// Nova disposição, depois de arrastar ou redimensionar.
    Layout(Vec<Value>),
    /// Esc ou "Concluir".
    DoneEditing,
    /// Os três seguintes só valem editando. Levam o id do widget na tela.
    OpenOptions(String),
    RemoveWidget(String),
    AddWidget,
    /// Clique num atalho.
    OpenShortcut(String),
}

impl Message {
    /// Qualquer outra coisa é ignorada.
    fn parse(body: &Value) -> Option<Self> {
        let id = || body["id"].as_str().filter(|id| (1..=200).contains(&id.len())).map(str::to_owned);
        Some(match body["type"].as_str()? {
            "openWallpaperGallery" => Self::OpenWallpaperGallery,
            "open" => Self::Open(links::url(body["url"].as_str()?)?.to_owned()),
            "openApp" => Self::OpenApp(id()?),
            "media" => Self::Media(Command::parse(body["action"].as_str()?, &body["position"])?),
            "profile" => Self::Profile(ProfileCommand::parse(body)?),
            "layout" => Self::Layout(body["items"].as_array()?.clone()),
            "doneEditing" => Self::DoneEditing,
            "openOptions" => Self::OpenOptions(id()?),
            "removeWidget" => Self::RemoveWidget(id()?),
            "addWidget" => Self::AddWidget,
            "openShortcut" => Self::OpenShortcut(id()?),
            _ => return None,
        })
    }
}

pub struct Desk {
    pub app: AppHandle,
    pub engine: Arc<Engine>,
    pub log: Arc<Log>,
    /// Id da tela em que a página está.
    pub screen: String,
    /// A janela da página, para responder.
    pub window: WebviewWindow,
}

impl Desk {
    fn receive(&self, body: &Value) {
        let Some(message) = Message::parse(body) else { return };
        if let Err(error) = self.follow(message) {
            self.log.write(&format!("pedido da página: {error}"));
        }
    }

    /// `deskweb.fetch`: responde quando o serviço responder.
    #[cfg_attr(not(windows), allow(dead_code))]
    fn fetch(&self, call: Value) {
        let (accounts, window, log) = (Arc::clone(&self.app.state::<Arc<Accounts>>()), self.window.clone(), Arc::clone(&self.log));
        std::thread::spawn(move || {
            let reply = json!({ "call": call["call"], "reply": accounts.fetch(&call) });
            if let Err(error) = window.eval(bridge::answer(&reply)) {
                log.write(&format!("resposta de uma conta: {error}"));
            }
        });
    }

    fn follow(&self, message: Message) -> Result<(), String> {
        let Self { app, engine, screen, .. } = self;
        let editing = engine.is_editing();
        match message {
            Message::OpenWallpaperGallery => settings_window::open_at(app, "wallpapers"),
            Message::Open(url) => native::open(url.as_ref())?,
            Message::OpenApp(id) => match links::app(&id) {
                Some(target) => native::open(target.as_ref())?,
                None => _ = native::bring_to_front(&id),
            },
            Message::Media(command) if engine.wants_now_playing() && !editing => media::send(command, Arc::clone(&self.log)),
            Message::Profile(ProfileCommand::Settings) => settings_window::open_at(app, "profiles"),
            Message::Profile(command) if !editing => engine.follow_widget(command, screen)?,
            Message::Layout(items) if editing => engine.arrange_widgets(&items, screen)?,
            Message::DoneEditing => engine.set_editing(false),
            Message::OpenOptions(id) if editing => settings_window::open_widget_options(app, screen, &id),
            Message::RemoveWidget(id) if editing => engine.remove_widget(&id, screen, None)?,
            Message::AddWidget if editing => settings_window::open_picker(app, screen),
            // Editando, o clique é para arrastar.
            Message::OpenShortcut(id) if !editing => desk_menu::open_shortcut(engine, &id, screen)?,
            _ => {}
        }
        Ok(())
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
            let from_app = Url::parse(&take_pwstr(source)).is_ok_and(|url| crate::interaction::is_app_page(&url));
            let mut message: Value = serde_json::from_str(&take_pwstr(text)).unwrap_or_default();
            if from_app && message["deskweb"].is_object() {
                desk.receive(&message["deskweb"]);
            }
            if from_app && message["deskwebAccount"].is_object() {
                desk.fetch(message["deskwebAccount"].take());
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

    #[test]
    fn reads_known_messages_and_ignores_the_rest() {
        assert_eq!(Message::parse(&json!({ "type": "openWallpaperGallery" })), Some(Message::OpenWallpaperGallery));
        assert_eq!(Message::parse(&json!({ "type": "media", "action": "seek", "position": 3 })), Some(Message::Media(Command::Seek(3.0))));
        assert_eq!(Message::parse(&json!({ "type": "profile", "action": "follow" })), Some(Message::Profile(ProfileCommand::Follow)));
        assert!(matches!(Message::parse(&json!({ "type": "open", "url": "https://a.com" })), Some(Message::Open(_))));
        assert_eq!(Message::parse(&json!({ "type": "openOptions", "id": "a" })), Some(Message::OpenOptions("a".into())));
        assert_eq!(Message::parse(&json!({ "type": "layout", "items": [] })), Some(Message::Layout(vec![])));
        for bad in [json!(null), json!({}), json!({ "type": "open", "url": "sem esquema" }), json!({ "type": "media", "action": "x" }), json!({ "type": "removeWidget", "id": "" })] {
            assert_eq!(Message::parse(&bad), None);
        }
    }
}
