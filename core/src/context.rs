//! O contexto que a página recebe em `window.deskweb` (contract/README.md).

use crate::agenda::CalendarFeed;
use crate::agents::AgentSession;
use crate::catalog::{PageWallpaper, Wallpaper};
use crate::format::ResolvedFormat;
use crate::inbox::Card;
use crate::now_playing::NowPlaying;
use crate::open_meteo::Weather;
use crate::platform::{Platform, Space};
use crate::profile_feed::ProfileFeed;
use crate::satellite::Orbit;
use crate::settings::{PageSettings, Settings};
use crate::widgets::Layer;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Screen {
    /// O mesmo enquanto for o mesmo monitor.
    pub id: String,
    pub name: String,
    /// 1 = principal
    pub index: usize,
}

/// Campos `None` vão como `null`: a página trata como "não tem".
#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Context {
    pub platform: &'static str,
    pub screen: Screen,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub space: Option<Space>,
    pub interactive: bool,
    pub settings: PageSettings,
    pub format: ResolvedFormat,
    pub reduced_motion: bool,
    pub calm: bool,
    /// Vazios com a conexão local desligada.
    pub agents: Vec<AgentSession>,
    pub inbox: Vec<Card>,
    pub weather: Option<Weather>,
    pub wallpaper: Option<PageWallpaper>,
    /// Só na página padrão, com a função ligada.
    pub now_playing: Option<NowPlaying>,
    /// Só na página padrão.
    pub widgets: Option<Layer>,
    /// Endereço de cada conta, por id. Só com widgets.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub accounts: Option<BTreeMap<String, String>>,
    pub calendar: Option<CalendarFeed>,
    /// Sem fonte no Windows: não há uma lista comum a todos os apps.
    pub reminders: Option<()>,
    /// Só com widgets, como a agenda.
    pub profiles: Option<ProfileFeed>,
    pub iss: Option<Orbit>,
}

impl Context {
    pub fn new(
        screen: Screen,
        settings: &Settings,
        wallpaper: Option<&Wallpaper>,
        weather: Option<&Weather>,
        platform: &dyn Platform,
    ) -> Self {
        Self {
            platform: "windows",
            screen,
            space: platform.space(),
            interactive: false,
            format: settings.formats.resolve(&platform.format()),
            reduced_motion: platform.reduced_motion() || settings.energy.reduces_motion(platform.power().as_ref()),
            calm: false,
            weather: weather.cloned(),
            wallpaper: wallpaper.map(|w| w.for_page(settings.page.wallpaper_options.as_ref())),
            settings: settings.page.clone(),
            agents: Vec::new(),
            inbox: Vec::new(),
            widgets: None,
            accounts: None,
            calendar: None,
            reminders: None,
            profiles: None,
            now_playing: None,
            iss: None,
        }
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::catalog::tests::sky;
    use crate::format::SystemFormat;
    use crate::platform::{Appearance, Connection, Power};
    use crate::testing::{fixture, normalized};
    use serde_json::{Value, from_value, json, to_value};

    pub struct FakePlatform {
        pub power: Option<Power>,
        pub connection: Option<Connection>,
        pub reduced_motion: bool,
    }

    impl Default for FakePlatform {
        fn default() -> Self {
            let example = fixture("system-windows");
            Self {
                power: from_value(example["power"].clone()).unwrap(),
                connection: from_value(example["network"].clone()).unwrap(),
                reduced_motion: false,
            }
        }
    }

    impl Platform for FakePlatform {
        fn format(&self) -> SystemFormat {
            SystemFormat { languages: vec!["pt-BR".into()], region: Some("BR".into()), uses_24_hour: true }
        }
        fn power(&self) -> Option<Power> {
            self.power.clone()
        }
        fn connection(&self) -> Option<Connection> {
            self.connection.clone()
        }
        fn appearance(&self) -> Appearance {
            Appearance::Dark
        }
        fn model(&self) -> Option<String> {
            Some("PC".into())
        }
        fn reduced_motion(&self) -> bool {
            self.reduced_motion
        }
        fn space(&self) -> Option<Space> {
            Some(Space { index: 2, id: 42, count: 3, fullscreen: false })
        }
    }

    /// Monta o contexto com os mesmos dados do exemplo e compara o JSON inteiro.
    #[test]
    fn matches_the_contract() {
        let example = fixture("context-windows");
        let mut settings = Settings::default();
        settings.page = PageSettings::from_value(&example["settings"]);
        let weather: Weather = from_value(example["weather"].clone()).unwrap();
        let screen = from_value(example["screen"].clone()).unwrap();
        let mut context = Context::new(screen, &settings, None, Some(&weather), &FakePlatform::default());
        context.iss = from_value(example["iss"].clone()).unwrap();
        assert_eq!(normalized(to_value(context).unwrap()), normalized(example));
    }

    #[test]
    fn wallpaper_goes_with_its_options() {
        let mut settings = Settings::default();
        settings.page.wallpaper_options = json!({ "clock": false }).as_object().cloned();
        let screen = Screen { id: "a".into(), name: "A".into(), index: 1 };
        let platform = FakePlatform { reduced_motion: true, ..FakePlatform::default() };
        let context = to_value(Context::new(screen, &settings, Some(&sky()), None, &platform)).unwrap();
        assert_eq!(context["wallpaper"]["options"]["clock"], false);
        assert_eq!(context["wallpaper"]["options"]["height"], 90);
        assert_eq!(context["weather"], Value::Null);
        assert_eq!(context["reducedMotion"], true);
    }
}
