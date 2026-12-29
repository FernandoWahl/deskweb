//! O que a página padrão pede ao app (`PageMessage` em Widgets.swift). Páginas por URL não têm este canal.

use crate::accounts::Accounts;
use crate::agents::Agents;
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
    /// `deskweb.openAgent(id)`: leva à janela da sessão.
    OpenAgent(String),
    /// `deskweb.answer(id, resposta)`: clique num botão do card.
    Answer(String, String),
    /// `deskweb.media(ação, posição)`
    Media(Command),
    /// `deskweb.profile(ação, { id, where, widget })`
    Profile(ProfileCommand),
    /// Nova disposição, depois de arrastar ou redimensionar.
    Layout(Vec<Value>),
    /// Esc ou "Concluir".
    DoneEditing,
    /// Os seguintes, até `AddWidget`, só valem editando. Levam o id do widget na tela.
    OpenOptions(String),
    RemoveWidget(String),
    /// Arrastando um widget para fora da página: o ponteiro, em px dela, e onde ele segura o widget (fração, de 0 a 1).
    Carry { id: String, pointer: (f64, f64), grab: (f64, f64) },
    /// O arraste para fora acabou: soltou (`true`) ou desistiu.
    CarryEnd(bool),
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
            "openAgent" => Self::OpenAgent(id()?),
            "answer" => Self::Answer(id()?, body["answer"].as_str()?.to_owned()),
            "media" => Self::Media(Command::parse(body["action"].as_str()?, &body["position"])?),
            "profile" => Self::Profile(ProfileCommand::parse(body)?),
            "layout" => Self::Layout(body["items"].as_array()?.clone()),
            "doneEditing" => Self::DoneEditing,
            "openOptions" => Self::OpenOptions(id()?),
            "removeWidget" => Self::RemoveWidget(id()?),
            "carry" => {
                let number = |key: &str| body[key].as_f64();
                let grab = (number("grabX")?.clamp(0.0, 1.0), number("grabY")?.clamp(0.0, 1.0));
                Self::Carry { id: id()?, pointer: (number("x")?, number("y")?), grab }
            }
            "carryEnd" => Self::CarryEnd(body["drop"] == true),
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
            Message::OpenAgent(id) if !editing => app.state::<Arc<Agents>>().open(&id),
            Message::Answer(id, answer) if !editing => app.state::<Arc<Agents>>().answer(&id, &answer),
            Message::Media(command) if engine.wants_now_playing() && !editing => media::send(command, Arc::clone(&self.log)),
            Message::Profile(ProfileCommand::Settings) => settings_window::open_at(app, "profiles"),
            Message::Profile(command) if !editing => engine.follow_widget(command, screen)?,
            Message::Layout(items) if editing => engine.arrange_widgets(&items, screen)?,
            Message::DoneEditing => engine.set_editing(false),
            Message::OpenOptions(id) if editing => settings_window::open_widget_options(app, screen, &id),
            Message::RemoveWidget(id) if editing => engine.remove_widget(&id, screen, None)?,
            Message::Carry { id, pointer, grab } => engine.carry(&id, screen, pointer, grab),
            Message::CarryEnd(dropped) => engine.end_carry(dropped)?,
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
        let carry = json!({ "type": "carry", "id": "a", "x": -40, "y": 12.5, "grabX": 0.25, "grabY": 7 });
        assert_eq!(Message::parse(&carry), Some(Message::Carry { id: "a".into(), pointer: (-40.0, 12.5), grab: (0.25, 1.0) }));
        assert_eq!(Message::parse(&json!({ "type": "carryEnd" })), Some(Message::CarryEnd(false)));
        assert_eq!(Message::parse(&json!({ "type": "openAgent", "id": "claude:1" })), Some(Message::OpenAgent("claude:1".into())));
        assert_eq!(Message::parse(&json!({ "type": "answer", "id": "q", "answer": "Sim" })), Some(Message::Answer("q".into(), "Sim".into())));
        for bad in [json!({ "type": "answer", "id": "q" }), json!({ "type": "carry", "id": "a", "x": 1 }), json!(null), json!({}), json!({ "type": "open", "url": "sem esquema" }), json!({ "type": "media", "action": "x" }), json!({ "type": "removeWidget", "id": "" })] {
            assert_eq!(Message::parse(&bad), None);
        }
    }
}
