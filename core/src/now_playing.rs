//! O que está tocando no computador, como a página recebe em `window.deskweb.nowPlaying` (NowPlaying.swift).

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// A posição não é mandada a cada segundo: a página calcula com `elapsed + (agora − elapsedAt) × rate`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct NowPlaying {
    pub app: Option<App>,
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub kind: Kind,
    pub playing: bool,
    /// 1 tocando, 0 em pausa.
    pub rate: f64,
    /// Segundos; nada em transmissão ao vivo.
    pub duration: Option<f64>,
    pub elapsed: Option<f64>,
    /// Momento da leitura de `elapsed`, em milissegundos desde 1970.
    pub elapsed_at: Option<f64>,
    /// `data:image/jpeg;base64,...`, até 320 px.
    pub artwork: Option<String>,
    pub artwork_width: Option<f64>,
    pub artwork_height: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct App {
    pub name: String,
    /// Identificador do app no Windows (AppUserModelID).
    pub bundle_id: Option<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Music,
    Video,
}

impl Kind {
    /// Vídeo se o app diz que é, se é navegador ou player, ou se a capa não é quadrada; senão, música.
    pub fn guess(app: &str, says_video: bool, artwork: Option<(f64, f64)>) -> Self {
        /// O último é o Firefox.
        const VIDEO_APPS: [&str; 8] = ["chrome", "msedge", "brave", "opera", "vivaldi", "vlc", "firefox", "308046b0af4a39cb"];
        let app = app.to_lowercase();
        let wide = artwork.is_some_and(|(w, h)| w > 0.0 && h > 0.0 && (w / h - 1.0).abs() > 0.1);
        if says_video || wide || VIDEO_APPS.iter().any(|a| app.contains(a)) { Self::Video } else { Self::Music }
    }
}

impl NowPlaying {
    fn position(&self, at: f64) -> Option<f64> {
        let since = self.elapsed_at.map_or(0.0, |read| (at - read).max(0.0) / 1000.0);
        let position = self.elapsed? + if self.playing { since * self.rate } else { 0.0 };
        Some(self.duration.map_or(position, |duration| position.min(duration)))
    }

    /// `next` é só o andamento normal do que já estava tocando? A página já sabe a posição: não precisa receber de novo.
    pub fn continues_in(&self, next: &Self) -> bool {
        const TOLERANCE: f64 = 1.5;
        let same = Self { elapsed: next.elapsed, elapsed_at: next.elapsed_at, ..self.clone() } == *next;
        let at = next.elapsed_at.unwrap_or(0.0);
        same && match (self.position(at), next.elapsed) {
            (Some(expected), Some(read)) => (expected - read).abs() <= TOLERANCE,
            (None, None) => true,
            _ => false,
        }
    }
}

/// Nome para mostrar quando o Windows não sabe o do app: "Spotify.exe", "SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify".
pub fn app_name(id: &str) -> String {
    // Um site aberto como app vem depois do ponto: "MSEdge._/C:/pasta/pagina.html".
    match id.split('.').next().unwrap_or(id) {
        "MSEdge" => return "Microsoft Edge".into(),
        "Chrome" => return "Google Chrome".into(),
        "308046B0AF4A39CB" => return "Firefox".into(),
        _ => {}
    }
    let name = id.rsplit(['!', '\\']).next().unwrap_or(id);
    name.strip_suffix(".exe").unwrap_or(name).to_owned()
}

/// Comando para o app que está tocando (`deskweb.media(...)` na página).
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Command {
    Play,
    Pause,
    Toggle,
    Next,
    Previous,
    /// Ir para a posição, em segundos.
    Seek(f64),
}

impl Command {
    pub fn parse(action: &str, position: &Value) -> Option<Self> {
        Some(match action {
            "play" => Self::Play,
            "pause" => Self::Pause,
            "toggle" => Self::Toggle,
            "next" => Self::Next,
            "previous" => Self::Previous,
            "seek" => Self::Seek(position.as_f64().filter(|p| *p >= 0.0)?),
            _ => return None,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{fixture, normalized};
    use serde_json::json;

    fn playing() -> NowPlaying {
        serde_json::from_value(fixture("context-full")["nowPlaying"].clone()).unwrap()
    }

    #[test]
    fn matches_the_contract() {
        let example = fixture("context-full")["nowPlaying"].clone();
        assert_eq!(normalized(serde_json::to_value(playing()).unwrap()), normalized(example));
    }

    #[test]
    fn normal_progress_is_not_news() {
        let before = NowPlaying { playing: true, rate: 1.0, elapsed: Some(10.0), elapsed_at: Some(1000.0), duration: Some(200.0), ..playing() };
        let after = |elapsed, elapsed_at| NowPlaying { elapsed: Some(elapsed), elapsed_at: Some(elapsed_at), ..before.clone() };
        assert!(before.continues_in(&after(15.2, 6000.0)));
        assert!(!before.continues_in(&after(90.0, 6000.0)), "foi para outro ponto");
        assert!(!before.continues_in(&NowPlaying { playing: false, ..after(15.0, 6000.0) }));
        assert!(!before.continues_in(&NowPlaying { title: Some("Outra".into()), ..after(15.0, 6000.0) }));
    }

    #[test]
    fn guesses_video_and_the_app_name() {
        assert_eq!(Kind::guess("Spotify.exe", false, Some((300.0, 300.0))), Kind::Music);
        assert_eq!(Kind::guess("Spotify.exe", false, Some((480.0, 270.0))), Kind::Video);
        assert_eq!(Kind::guess("MSEdge", false, None), Kind::Video);
        for (id, name) in [("Spotify.exe", "Spotify"), ("SpotifyAB.SpotifyMusic_zpdn!Spotify", "Spotify"), ("MSEdge._/C:/a.html", "Microsoft Edge")] {
            assert_eq!(app_name(id), name);
        }
    }

    #[test]
    fn commands_from_the_page() {
        assert_eq!(Command::parse("toggle", &Value::Null), Some(Command::Toggle));
        assert_eq!(Command::parse("seek", &json!(42.5)), Some(Command::Seek(42.5)));
        for (action, position) in [("seek", Value::Null), ("seek", json!(-1)), ("apagar", Value::Null)] {
            assert_eq!(Command::parse(action, &position), None);
        }
    }
}
