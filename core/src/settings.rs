//! Ajustes em disco. `page` tem o mesmo formato de `PageSettings.swift`, para o backup servir nos dois sistemas.

use crate::accounts::Account;
use crate::agenda::CalendarSource;
use crate::agents::AgentSettings;
use crate::auto_backup::AutoBackup;
use crate::backup::{BackupProfiles, BackupScreen};
use crate::energy::EnergySettings;
use crate::format::FormatSettings;
use crate::lock_screen::LockScreenSettings;
use crate::profile_automation::ProfileSchedule;
use crate::media_files;
use crate::profiles::{ContentKind, Contents, Profile, contents, new_id, shown_url};
use crate::time::Seconds;
use crate::widgets::ScreenWidgets;
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::{fs, io};

pub type Options = Map<String, Value>;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum MetricGroup {
    Cpu,
    Memory,
    Network,
    Disk,
    Power,
    Gpu,
    System,
    Activity,
    Docker,
}

impl MetricGroup {
    /// Na ordem em que o painel mostra.
    pub const ALL: [Self; 9] = [
        Self::Cpu,
        Self::Memory,
        Self::Network,
        Self::Disk,
        Self::Power,
        Self::Gpu,
        Self::System,
        Self::Activity,
        Self::Docker,
    ];
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PageSettings {
    pub opacity: f64,
    pub widget_opacity: f64,
    pub clock: bool,
    pub seconds: bool,
    pub date: bool,
    pub context: bool,
    pub template: String,
    pub city: String,
    pub latitude: f64,
    pub longitude: f64,
    pub info: bool,
    pub info_bottom: i64,
    pub sky_context: bool,
    pub sky_clock: bool,
    pub sky_date: bool,
    pub sky_place: bool,
    pub landscape: String,
    pub sun_path: bool,
    pub weather: bool,
    pub weather_effects: bool,
    pub weather_info: bool,
    pub panel_groups: Vec<MetricGroup>,
    pub panel_layout: String,
    pub panel_clock: bool,
    pub panel_charts: bool,
    pub panel_alerts: bool,
    /// Papel de parede escolhido ("ceu-mar").
    #[serde(skip_serializing_if = "Option::is_none")]
    pub wallpaper_id: Option<String>,
    /// O que a pessoa mudou nas opções dele; o resto usa o padrão do manifesto.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub wallpaper_options: Option<Options>,
}

impl Default for PageSettings {
    fn default() -> Self {
        Self::from_value(&Value::Null)
    }
}

impl PageSettings {
    /// Chave ausente (versão antiga) ou inválida fica com o padrão, sem perder as outras.
    pub fn from_value(value: &Value) -> Self {
        let flag = |key: &str, default: bool| read(value, key).unwrap_or(default);
        let number = |key: &str, default: f64, min: f64, max: f64| read(value, key).unwrap_or(default).clamp(min, max);
        let one_of = |key: &str, options: &[&str]| {
            value[key].as_str().filter(|v| options.contains(v)).unwrap_or(options[0]).to_owned()
        };
        Self {
            opacity: number("opacity", 1.0, 0.2, 1.0),
            widget_opacity: number("widgetOpacity", 1.0, 0.2, 1.0),
            clock: flag("clock", true),
            seconds: flag("seconds", false),
            date: flag("date", true),
            context: flag("context", true),
            template: one_of("template", &["sky", "classic", "panel"]),
            city: read(value, "city").unwrap_or_else(|| "São Paulo".into()),
            latitude: number("latitude", -23.5505, -90.0, 90.0),
            longitude: number("longitude", -46.6333, -180.0, 180.0),
            info: flag("info", true),
            info_bottom: read(value, "infoBottom").unwrap_or(90).clamp(24, 240),
            sky_context: flag("skyContext", false),
            sky_clock: flag("skyClock", true),
            sky_date: flag("skyDate", true),
            sky_place: flag("skyPlace", true),
            landscape: one_of(
                "landscape",
                &["mountains", "hills", "dunes", "sea", "city", "forest", "lake", "field", "station"],
            ),
            sun_path: flag("sunPath", true),
            weather: flag("weather", false),
            weather_effects: flag("weatherEffects", true),
            weather_info: flag("weatherInfo", true),
            panel_groups: groups(&value["panelGroups"]),
            panel_layout: one_of("panelLayout", &["grid", "column"]),
            panel_clock: flag("panelClock", true),
            panel_charts: flag("panelCharts", true),
            panel_alerts: flag("panelAlerts", true),
            wallpaper_id: read(value, "wallpaperId"),
            wallpaper_options: read(value, "wallpaperOptions"),
        }
    }
}

/// Os grupos conhecidos da lista, na ordem do painel; sem lista, os padrões.
fn groups(value: &Value) -> Vec<MetricGroup> {
    use MetricGroup::*;
    let Some(names) = value.as_array() else { return vec![Cpu, Memory, Network, Disk, Power, System] };
    let chosen: Vec<MetricGroup> = names.iter().filter_map(|n| serde_json::from_value(n.clone()).ok()).collect();
    MetricGroup::ALL.into_iter().filter(|g| chosen.contains(g)).collect()
}

/// Ajustes › Monitoramento.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MetricSettings {
    /// Segundos entre as leituras.
    pub interval: u64,
    pub groups: Vec<MetricGroup>,
    /// "Tocando agora": desligado até a pessoa ligar, porque é pessoal.
    pub now_playing: bool,
    /// Eventos da agenda nos widgets. Também é pessoal.
    pub calendar: bool,
}

impl MetricSettings {
    pub const INTERVALS: [u64; 5] = [1, 2, 5, 10, 30];

    fn from_value(value: &Value) -> Self {
        let interval = value["interval"].as_f64().map(|i| i as u64).filter(|i| Self::INTERVALS.contains(i));
        Self {
            interval: interval.unwrap_or(2),
            groups: groups(&value["groups"]),
            now_playing: read(value, "nowPlaying").unwrap_or(false),
            calendar: read(value, "calendar").unwrap_or(false),
        }
    }
}

/// Ajustes › Telas e URLs. Gravado com os nomes de campo do perfil do Mac (`defaultURL` e `urls`).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ScreenPages {
    /// Usada por toda tela sem URL própria; sem ela, a página padrão.
    pub default_url: Option<String>,
    /// URL própria, pelo id da tela.
    pub urls: BTreeMap<String, String>,
    /// Nome de cada tela já vista, pelo id.
    pub names: BTreeMap<String, String>,
    /// O que cada tela mostra, quando a pessoa escolheu.
    pub contents: Contents,
    /// Telas com perfil fixo (id da tela → id do perfil), iguais em todos os perfis. As outras seguem o ativo.
    pub profiles: BTreeMap<String, String>,
    /// Apelido de cada tela, igual em todos os perfis.
    pub aliases: BTreeMap<String, String>,
}

impl ScreenPages {
    fn from_value(value: &Value) -> Self {
        Self {
            default_url: clean_text(value["defaultURL"].as_str()),
            urls: texts(&value["urls"]),
            names: texts(&value["screens"]),
            contents: contents(&value["contents"]),
            profiles: texts(&value["screenProfiles"]),
            aliases: texts(&value["screenAliases"]),
        }
    }

    /// URL que a tela mostra, se mostra uma.
    pub fn url(&self, screen: &str) -> Option<&str> {
        shown_url(&self.contents, &self.urls, self.default_url.as_ref(), screen)
    }

    /// A tela fica com o papel de parede do sistema.
    pub fn is_empty(&self, screen: &str) -> bool {
        self.contents.get(screen).is_some_and(|c| c.kind == ContentKind::None)
    }

    /// Tudo o que a pessoa digitou.
    pub fn all(&self) -> impl Iterator<Item = &str> {
        self.default_url.iter().chain(self.urls.values()).map(String::as_str)
    }
}

/// Sem espaços em volta; vazio é nada.
pub(crate) fn clean_text(text: Option<&str>) -> Option<String> {
    text.map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned)
}

/// Os textos de um objeto JSON, sem os vazios.
pub(crate) fn texts(value: &Value) -> BTreeMap<String, String> {
    let entries = value.as_object().into_iter().flatten();
    entries.filter_map(|(id, text)| Some((id.clone(), clean_text(text.as_str())?))).collect()
}

pub(crate) fn read<T: DeserializeOwned>(value: &Value, key: &str) -> Option<T> {
    value.get(key).and_then(|v| serde_json::from_value(v.clone()).ok())
}

/// Procura de versões novas e o que a pessoa já viu.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct UpdateSettings {
    pub automatic: bool,
    /// Instala sozinho a versão nova dos papéis de parede da galeria.
    pub wallpapers: bool,
    pub last_check: Option<Seconds>,
    /// Última versão que abriu, para o "O que há de novo".
    pub last_seen: Option<String>,
}

impl UpdateSettings {
    fn from_value(value: &Value) -> Self {
        Self {
            automatic: read(value, "automatic").unwrap_or(true),
            wallpapers: read(value, "wallpapers").unwrap_or(true),
            last_check: read(value, "lastCheck"),
            last_seen: read(value, "lastSeen"),
        }
    }
}

/// Por que os widgets não aparecem numa tela.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase", tag = "why")]
pub enum Blocked {
    /// Ela usa sempre outro perfil.
    Profile { name: String },
    Url,
    /// O DeskWeb não aparece nela.
    Empty,
}

/// `page`, `lock_screen`, as URLs e o conteúdo das telas em `pages` são do perfil ativo; o resto vale para todos.
#[derive(Clone, Debug, PartialEq)]
pub struct Settings {
    /// Papel de parede ligado.
    pub enabled: bool,
    pub page: PageSettings,
    pub formats: FormatSettings,
    pub energy: EnergySettings,
    pub metrics: MetricSettings,
    pub pages: ScreenPages,
    /// Modo interação sempre ligado, também depois de reabrir o app.
    pub interaction_pinned: bool,
    /// A apresentação abriu na instalação e ainda não foi fechada.
    pub intro_pending: bool,
    /// Usar a localização do computador no lugar da cidade escolhida.
    pub follows_location: bool,
    pub updates: UpdateSettings,
    pub auto_backup: AutoBackup,
    pub lock_screen: LockScreenSettings,
    pub agents: AgentSettings,
    /// Têm chaves de acesso: nunca vão para uma página.
    pub accounts: Vec<Account>,
    /// O endereço costuma ser secreto: quem o tem lê a agenda.
    pub calendars: Vec<CalendarSource>,
    pub schedule: ProfileSchedule,
    /// O Padrão primeiro. No ativo, a página e as URLs daqui podem estar velhas: leia por `profiles()`.
    stored: Vec<Profile>,
    active: String,
}

impl Default for Settings {
    fn default() -> Self {
        Self::from_value(&Value::Null)
    }
}

impl Settings {
    pub fn from_value(value: &Value) -> Self {
        let mut settings = Self {
            enabled: read(value, "enabled").unwrap_or(true),
            page: PageSettings::from_value(&value["page"]),
            formats: FormatSettings::from_value(&value["page"]["formats"]),
            energy: EnergySettings::from_value(&value["page"]["energy"]),
            metrics: MetricSettings::from_value(&value["metrics"]),
            pages: ScreenPages::from_value(value),
            interaction_pinned: read(value, "interactionPinned").unwrap_or(false),
            intro_pending: read(value, "introPending").unwrap_or(false),
            follows_location: read(value, "followsLocation").unwrap_or(false),
            updates: UpdateSettings::from_value(&value["updates"]),
            auto_backup: AutoBackup::from_value(&value["autoBackup"]),
            lock_screen: LockScreenSettings::from_value(&value["page"]["lockScreen"]),
            agents: AgentSettings::from_value(&value["agents"]),
            // Uma conta ilegível não leva as outras.
            accounts: value["accounts"].as_array().into_iter().flatten().filter_map(|a| Account::deserialize(a).ok()).collect(),
            calendars: value["calendars"].as_array().into_iter().flatten().filter_map(|c| CalendarSource::deserialize(c).ok()).collect(),
            schedule: ProfileSchedule::from_value(&value["profileSchedule"]),
            stored: value["profiles"].as_array().into_iter().flatten().filter_map(Profile::from_value).collect(),
            active: read(value, "activeProfile").unwrap_or_else(|| Profile::DEFAULT_ID.into()),
        };
        // Quem usava o app antes dos perfis fica com tudo no Padrão.
        settings.keep_default();
        if settings.profile(&settings.active).is_none() {
            settings.active = Profile::DEFAULT_ID.into();
            settings.load_active();
        }
        settings
    }

    fn keep_default(&mut self) {
        if !self.stored.iter().any(Profile::is_default) {
            self.stored.insert(0, Profile::blank(Profile::DEFAULT_ID, "Padrão"));
        }
    }

    /// Perfis, regras e telas conhecidas para o backup, `connected` primeiro.
    pub fn backup_profiles(&self, connected: &[BackupScreen]) -> BackupProfiles {
        let known = self.pages.names.iter().filter(|(id, _)| !connected.iter().any(|s| s.id == **id));
        let others = known.map(|(id, name)| BackupScreen { id: id.clone(), name: name.clone() });
        BackupProfiles {
            profiles: self.profiles(),
            active: self.active.clone(),
            schedule: self.schedule.clone(),
            screens: connected.iter().cloned().chain(others).collect(),
            screen_profiles: self.pages.profiles.clone(),
            aliases: self.pages.aliases.clone(),
        }
    }

    /// Troca todos os perfis pelos do backup, já ajustados às telas conectadas.
    pub fn restore_profiles(&mut self, backup: BackupProfiles, connected: &[String]) {
        let BackupProfiles { profiles, active, schedule, screens, screen_profiles, aliases } = backup.adapted(connected);
        (self.pages.profiles, self.pages.aliases) = (screen_profiles, aliases);
        (self.stored, self.schedule, self.active) = (profiles, schedule, active);
        self.keep_default();
        if self.profile(&self.active).is_none() {
            self.active = Profile::DEFAULT_ID.into();
        }
        for screen in screens {
            self.pages.names.entry(screen.id).or_insert(screen.name);
        }
        self.load_active();
    }

    /// O que vale para o app todo, no formato do backup do Mac. Sem o token: ele vale só no computador em que foi gerado.
    pub fn backup(&self) -> Value {
        let agents = AgentSettings { token: String::new(), ..self.agents.clone() };
        json!({
            "metrics": self.metrics, "formats": self.formats, "energy": self.energy, "agents": agents,
            "checksUpdates": self.updates.automatic,
            "updatesWallpapers": self.updates.wallpapers,
            "followsLocation": self.follows_location,
        })
    }

    pub fn restore(&mut self, backup: &Value) {
        self.metrics = MetricSettings::from_value(&backup["metrics"]);
        self.formats = FormatSettings::from_value(&backup["formats"]);
        self.energy = EnergySettings::from_value(&backup["energy"]);
        self.agents = AgentSettings { token: std::mem::take(&mut self.agents.token), ..AgentSettings::from_value(&backup["agents"]) };
        self.updates.automatic = read(backup, "checksUpdates").unwrap_or(true);
        self.follows_location = read(backup, "followsLocation").unwrap_or(false);
        self.updates.wallpapers = read(backup, "updatesWallpapers").unwrap_or(true);
    }

    /// Troca o de mesmo id, ou põe no fim. Os perfis guardam o nome: um calendário renomeado continua valendo neles.
    pub fn save_calendar(&mut self, calendar: CalendarSource) {
        let Some(known) = self.calendars.iter_mut().find(|c| c.id == calendar.id) else { return self.calendars.push(calendar) };
        let (before, name) = (std::mem::replace(&mut known.name, calendar.name.clone()), calendar.name.clone());
        *known = calendar;
        let chosen = self.stored.iter_mut().flat_map(|p| &mut p.meeting.calendars).chain(&mut self.schedule.holiday_calendar);
        chosen.filter(|c| **c == before).for_each(|c| c.clone_from(&name));
    }

    pub fn active_profile(&self) -> &str {
        &self.active
    }

    pub fn profile(&self, id: &str) -> Option<&Profile> {
        self.stored.iter().find(|p| p.id == id)
    }

    /// Todos, já com o que está em uso no ativo.
    pub fn profiles(&self) -> Vec<Profile> {
        let mut settings = self.clone();
        settings.store_active();
        settings.stored
    }

    fn slot(&mut self) -> &mut Profile {
        let index = self.stored.iter().position(|p| p.id == self.active).expect("o perfil ativo existe");
        &mut self.stored[index]
    }

    fn store_active(&mut self) {
        let (page, lock_screen) = (self.page.clone(), self.lock_screen.clone());
        let (default_url, urls, contents) = (self.pages.default_url.clone(), self.pages.urls.clone(), self.pages.contents.clone());
        let slot = self.slot();
        *slot = Profile { page, lock_screen, default_url, urls, contents, ..slot.clone() };
    }

    fn load_active(&mut self) {
        let Profile { page, lock_screen, default_url, urls, contents, .. } = self.slot().clone();
        (self.page, self.lock_screen) = (page, lock_screen);
        (self.pages.default_url, self.pages.urls, self.pages.contents) = (default_url, urls, contents);
    }

    /// Devolve se o perfil existe.
    pub fn activate(&mut self, id: &str) -> bool {
        let exists = self.profile(id).is_some();
        if exists {
            self.store_active();
            self.active = id.to_owned();
            self.load_active();
        }
        exists
    }

    /// Muda um perfil, ativo ou não. O id e a existência dele não mudam.
    pub fn edit_profile(&mut self, id: &str, edit: impl FnOnce(&mut Profile)) {
        self.store_active();
        if let Some(profile) = self.stored.iter_mut().find(|p| p.id == id) {
            edit(profile);
            profile.id = id.to_owned();
        }
        self.load_active();
    }

    /// Perfil que vale na tela: o fixo dela, se ele existe, senão o ativo.
    pub fn profile_on(&self, screen: &str) -> &str {
        self.fixed_profile(screen).map_or(&self.active, |p| &p.id)
    }

    pub fn fixed_profile(&self, screen: &str) -> Option<&Profile> {
        self.pages.profiles.get(screen).and_then(|id| self.profile(id))
    }

    /// Por que os widgets de um perfil não aparecem numa tela.
    pub fn widgets_blocked(&self, screen: &str, profile: Option<&str>) -> Option<Blocked> {
        let profile = profile.unwrap_or(self.profile_on(screen));
        if let Some(fixed) = self.fixed_profile(screen).filter(|p| p.id != profile) {
            return Some(Blocked::Profile { name: fixed.name.clone() });
        }
        let mut shown = self.clone();
        shown.activate(profile);
        if shown.pages.is_empty(screen) {
            return Some(Blocked::Empty);
        }
        shown.pages.url(screen).map(|_| Blocked::Url)
    }

    /// O que a tela mostra no perfil que vale nela.
    pub fn shown_on(&self, screen: &str) -> ContentKind {
        let pages = self.for_screen(screen).pages;
        if pages.is_empty(screen) {
            ContentKind::None
        } else if pages.url(screen).is_some() {
            ContentKind::Site
        } else {
            pages.contents.get(screen).filter(|c| c.kind == ContentKind::Media).map_or(ContentKind::Wallpaper, |c| c.kind)
        }
    }

    /// Os ajustes como valem numa tela: no perfil dela e com as fotos e os vídeos escolhidos só para ela.
    pub fn for_screen(&self, screen: &str) -> Self {
        let mut own = self.clone();
        let profile = self.profile_on(screen);
        if profile != self.active {
            own.activate(profile);
        }
        if let Some(content) = own.pages.contents.get(screen).filter(|c| c.kind == ContentKind::Media) {
            let (id, key) = media_files::WALLPAPER;
            own.page.wallpaper_options.get_or_insert_default().insert(key.to_owned(), json!(content.media));
            own.page.wallpaper_id = Some(id.to_owned());
        }
        own
    }

    /// Widgets da tela num perfil (o ativo, se ele não existir).
    pub fn screen_widgets(&self, profile: &str, screen: &str) -> ScreenWidgets {
        let profile = self.profile(profile).or(self.profile(&self.active));
        ScreenWidgets::from_value(profile.and_then(|p| p.widgets.get(screen)).unwrap_or(&Value::Null))
    }

    pub fn set_screen_widgets(&mut self, profile: &str, screen: &str, widgets: &ScreenWidgets) -> serde_json::Result<()> {
        let widgets = serde_json::to_value(widgets)?;
        self.edit_profile(profile, |p| _ = p.widgets.insert(screen.to_owned(), widgets));
        Ok(())
    }

    /// Em quantas telas, de todos os perfis, um widget aparece.
    pub fn screens_using(&self, widget: &str) -> usize {
        let screens = self.stored.iter().flat_map(|p| p.widgets.values());
        screens.filter(|s| ScreenWidgets::from_value(s).widgets.iter().any(|w| w.widget == widget)).count()
    }

    /// O widget foi apagado: sai de todas as telas de todos os perfis.
    pub fn forget_widget(&mut self, widget: &str) {
        for screen in self.stored.iter_mut().flat_map(|p| p.widgets.values_mut()) {
            if let Some(items) = screen["widgets"].as_array_mut() {
                items.retain(|item| item["widget"] != widget);
            }
        }
    }

    /// O arquivo do papel de parede foi apagado: os perfis que o usavam voltam ao de fábrica.
    pub fn forget_wallpaper(&mut self, id: &str) {
        let pages = self.stored.iter_mut().map(|p| &mut p.page).chain([&mut self.page]);
        pages.filter(|page| page.wallpaper_id.as_deref() == Some(id)).for_each(|page| page.wallpaper_id = None);
    }

    /// Quantos widgets, em todos os perfis, usam a conta.
    pub fn account_uses(&self, id: &str) -> usize {
        let screens = self.stored.iter().flat_map(|p| p.widgets.values());
        let items = screens.flat_map(|screen| screen["widgets"].as_array().into_iter().flatten());
        items.filter(|item| item["options"].as_object().is_some_and(|options| options.values().any(|value| value == id))).count()
    }

    /// Cópia de `source`, ou em branco. Fica no fim da lista; devolve o id.
    pub fn create_profile(&mut self, name: &str, symbol: &str, color: &str, source: Option<&str>) -> String {
        self.store_active();
        let id = new_id();
        let mut profile = source.and_then(|s| self.profile(s)).cloned().unwrap_or_else(|| Profile::blank(&id, name));
        profile.id.clone_from(&id);
        profile.restyle(Some(name), Some(symbol), Some(color));
        self.stored.push(profile);
        id
    }

    /// Acrescenta um perfil já montado (temas).
    pub fn add_profile(&mut self, profile: Profile) {
        self.store_active();
        self.stored.push(profile);
    }

    /// O Padrão fica; apagar o ativo volta para ele. Regras e reuniões que apontavam para o perfil somem.
    pub fn delete_profile(&mut self, id: &str) {
        if id == Profile::DEFAULT_ID {
            return;
        }
        if self.active == id {
            self.activate(Profile::DEFAULT_ID);
        }
        self.stored.retain(|p| p.id != id);
        self.pages.profiles.retain(|_, profile| profile != id);
        self.schedule.forget(id);
        for meeting in self.stored.iter_mut().map(|p| &mut p.meeting) {
            if meeting.target_profile.as_deref() == Some(id) {
                (meeting.action, meeting.target_profile) = Default::default();
            }
        }
    }

    /// O que a janela de ajustes salva: a página e as URLs no perfil editado, o resto para todos. Uma tela tirada da
    /// lista perde a URL em todos os perfis.
    pub fn save_edited(&mut self, edited: Self, profile: &str) {
        let Self { page, formats, energy, metrics, pages, lock_screen, follows_location, .. } = edited;
        (self.formats, self.energy, self.metrics, self.follows_location) = (formats, energy, metrics, follows_location);
        let active = self.active.clone();
        self.activate(profile);
        (self.page, self.lock_screen) = (page, lock_screen);
        let before = std::mem::replace(&mut self.pages, pages).names;
        self.activate(&active);
        for id in before.keys().filter(|id| !self.pages.names.contains_key(*id)) {
            self.pages.urls.remove(id);
            self.pages.contents.remove(id);
            self.pages.profiles.remove(id);
            self.pages.aliases.remove(id);
            for profile in &mut self.stored {
                profile.urls.remove(id);
                profile.contents.remove(id);
            }
        }
    }

    /// Como no Mac, formatos, energia e tela de bloqueio ficam dentro de `page`.
    pub fn to_value(&self) -> serde_json::Result<Value> {
        let mut page = serde_json::to_value(&self.page)?;
        page["formats"] = serde_json::to_value(&self.formats)?;
        page["lockScreen"] = serde_json::to_value(&self.lock_screen)?;
        page["energy"] = serde_json::to_value(&self.energy)?;
        let mut value = json!({ "enabled": self.enabled, "page": page, "metrics": self.metrics });
        value["interactionPinned"] = json!(self.interaction_pinned);
        value["introPending"] = json!(self.intro_pending);
        value["followsLocation"] = json!(self.follows_location);
        value["updates"] = json!(self.updates);
        value["autoBackup"] = json!(self.auto_backup);
        value["agents"] = json!(self.agents);
        value["accounts"] = json!(self.accounts);
        value["calendars"] = json!(self.calendars);
        value["defaultURL"] = json!(self.pages.default_url);
        value["urls"] = json!(self.pages.urls);
        value["screens"] = json!(self.pages.names);
        value["contents"] = json!(self.pages.contents);
        value["screenProfiles"] = json!(self.pages.profiles);
        value["screenAliases"] = json!(self.pages.aliases);
        value["profiles"] = self.profiles().iter().map(Profile::to_value).collect::<serde_json::Result<_>>()?;
        value["activeProfile"] = json!(self.active);
        value["profileSchedule"] = json!(self.schedule);
        Ok(value)
    }
}

pub struct SettingsFile {
    path: PathBuf,
}

impl SettingsFile {
    pub fn new(path: PathBuf) -> Self {
        Self { path }
    }

    /// Ainda não há ajustes gravados: é a primeira vez que o app abre.
    pub fn is_missing(&self) -> bool {
        !self.path.exists()
    }

    /// Sem arquivo, os padrões. Um arquivo ilegível é guardado ao lado, como `.invalido`, antes de usar os padrões:
    /// a próxima gravação apagaria o que a pessoa tinha. Outros erros (sem permissão) não mexem em nada.
    pub fn load(&self) -> io::Result<Settings> {
        let text = match fs::read(&self.path) {
            Ok(text) => text,
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Settings::default()),
            Err(error) => return Err(error),
        };
        match serde_json::from_slice::<Value>(&text) {
            Ok(value) if value.is_object() => Ok(Settings::from_value(&value)),
            _ => {
                fs::rename(&self.path, self.path.with_extension("json.invalido"))?;
                Ok(Settings::default())
            }
        }
    }

    pub fn save(&self, settings: &Settings) -> io::Result<()> {
        write_atomically(&self.path, &serde_json::to_vec_pretty(&settings.to_value()?)?)
    }
}

/// Grava ao lado e troca: se a energia cair no meio, fica o arquivo antigo inteiro.
pub fn write_atomically(path: &Path, content: &[u8]) -> io::Result<()> {
    if let Some(folder) = path.parent() {
        fs::create_dir_all(folder)?;
    }
    let mut temporary = path.as_os_str().to_owned();
    temporary.push(".tmp");
    let mut file = fs::File::create(&temporary)?;
    io::Write::write_all(&mut file, content)?;
    file.sync_all()?;
    drop(file);
    fs::rename(&temporary, path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{TempFolder, fixture};
    use crate::widgets::{Placement, Size};

    fn file(folder: &TempFolder) -> SettingsFile {
        SettingsFile::new(folder.path().join("DeskWeb/settings.json"))
    }

    #[test]
    fn starts_with_defaults_and_keeps_what_was_saved() {
        let folder = TempFolder::new();
        let mut settings = file(&folder).load().unwrap();
        assert_eq!(settings, Settings::default());
        settings.enabled = false;
        settings.interaction_pinned = true;
        settings.updates.last_seen = Some("0.1.0".into());
        settings.page.wallpaper_id = Some("ceu-mar".into());
        settings.page.wallpaper_options = json!({ "clock": false }).as_object().cloned();
        settings.formats.language = "es".into();
        file(&folder).save(&settings).unwrap();
        file(&folder).save(&settings).unwrap();
        assert_eq!(file(&folder).load().unwrap().to_value().unwrap(), settings.to_value().unwrap());
        assert_eq!(fs::read_dir(folder.path().join("DeskWeb")).unwrap().count(), 1, "não sobra arquivo temporário");
    }

    #[test]
    fn unreadable_file_is_kept_aside() {
        let folder = TempFolder::new();
        let path = folder.path().join("DeskWeb/settings.json");
        for broken in ["{\"page\":", "[]"] {
            write_atomically(&path, broken.as_bytes()).unwrap();
            assert_eq!(file(&folder).load().unwrap(), Settings::default());
            assert!(!path.exists());
            assert_eq!(fs::read_to_string(path.with_extension("json.invalido")).unwrap(), broken);
        }
    }

    #[test]
    fn energy_and_metrics_are_saved_like_on_the_mac() {
        let saved = json!({
            "metrics": { "interval": 5, "groups": ["disk", "cpu"] },
            "page": { "energy": { "battery": "always" } }
        });
        let value = Settings::from_value(&saved).to_value().unwrap();
        assert_eq!(value["metrics"], json!({ "interval": 5, "groups": ["cpu", "disk"], "nowPlaying": false, "calendar": false }));
        assert_eq!(value["page"]["energy"]["battery"], "always");
        assert_eq!(value["page"]["energy"]["pauseWhenCovered"], true);
        assert_eq!(Settings::from_value(&json!({ "metrics": { "interval": 3 } })).metrics.interval, 2);
    }

    #[test]
    fn each_screen_uses_its_own_url_or_the_default() {
        let saved = json!({ "defaultURL": " example.com ", "urls": { "a": "localhost:5173", "b": " " }, "screens": { "a": "Dell" } });
        let settings = Settings::from_value(&saved);
        assert_eq!(settings.pages.url("a"), Some("localhost:5173"));
        assert_eq!(settings.pages.url("b"), Some("example.com"));
        assert_eq!(Settings::from_value(&settings.to_value().unwrap()).pages, settings.pages);
        assert_eq!(Settings::default().pages.url("a"), None);
    }

    #[test]
    fn profiles_swap_page_and_urls_and_share_the_rest() {
        let mut settings = Settings::from_value(&json!({ "page": { "city": "Recife" }, "urls": { "a": "x.com" }, "screens": { "a": "Dell" } }));
        assert_eq!(settings.active_profile(), "default");
        let copy = settings.create_profile("Trabalho", "briefcase", "red", Some("default"));
        let blank = settings.create_profile("Foco", "moon", "blue", None);
        assert!(settings.activate(&copy) && !settings.activate("sumiu"));
        settings.page.city = "Natal".into();
        settings.formats.language = "es".into();

        // O arquivo guarda os três, e reabrir continua no mesmo.
        let mut settings = Settings::from_value(&settings.to_value().unwrap());
        assert_eq!((settings.active_profile(), settings.page.city.as_str()), (copy.as_str(), "Natal"));
        settings.activate(&blank);
        assert_eq!((settings.page.city.as_str(), settings.pages.url("a")), ("São Paulo", None));
        assert_eq!((settings.formats.language.as_str(), settings.pages.names.len()), ("es", 1));
        settings.activate("default");
        assert_eq!((settings.page.city.as_str(), settings.pages.url("a")), ("Recife", Some("x.com")));

        settings.edit_profile(&copy, |p| p.meeting.target_profile = Some(blank.clone()));
        settings.schedule.fallback_profile = blank.clone();
        settings.activate(&blank);
        settings.delete_profile(&blank);
        settings.delete_profile("default");
        assert_eq!((settings.active_profile(), settings.profiles().len()), ("default", 2));
        assert_eq!(settings.schedule.fallback_profile, "default");
        assert_eq!(settings.profile(&copy).unwrap().meeting.target_profile, None);
    }

    #[test]
    fn saving_another_profile_leaves_the_active_one() {
        let mut settings = Settings::from_value(&json!({ "urls": { "a": "x.com" }, "screens": { "a": "Dell", "b": "LG" } }));
        let other = settings.create_profile("Trabalho", "briefcase", "red", Some("default"));
        let mut edited = settings.clone();
        edited.activate(&other);
        edited.page.city = "Natal".into();
        edited.metrics.interval = 10;
        edited.pages.names.remove("a");
        settings.save_edited(edited, &other);
        assert_eq!((settings.active_profile(), settings.page.city.as_str(), settings.metrics.interval), ("default", "São Paulo", 10));
        let saved = settings.profile(&other).unwrap();
        assert_eq!(saved.page.city, "Natal");
        assert!(saved.urls.is_empty() && settings.pages.urls.is_empty(), "tela esquecida");
    }

    #[test]
    fn widgets_belong_to_a_screen_of_a_profile() {
        let mut settings = Settings::default();
        let other = settings.create_profile("Trabalho", "briefcase", "red", None);
        let mut screen = settings.screen_widgets("default", "a");
        screen.widgets.push(Placement::new("user:cpu", (1, 0), Size { w: 1, h: 1 }));
        for profile in ["default", &other] {
            settings.set_screen_widgets(profile, "a", &screen).unwrap();
        }
        let mut settings = Settings::from_value(&settings.to_value().unwrap());
        assert_eq!(settings.screen_widgets("default", "a"), screen);
        assert_eq!(settings.screen_widgets("default", "b"), ScreenWidgets::default());
        assert_eq!(settings.screens_using("user:cpu"), 2);
        settings.forget_widget("user:cpu");
        assert_eq!((settings.screens_using("user:cpu"), settings.screen_widgets(&other, "a").widgets.len()), (0, 0));
    }

    #[test]
    fn a_deleted_wallpaper_leaves_every_profile() {
        let mut settings = Settings::default();
        settings.page.wallpaper_id = Some("meu".into());
        settings.create_profile("Trabalho", "briefcase", "red", None);
        settings.forget_wallpaper("outro");
        assert_eq!(settings.page.wallpaper_id.as_deref(), Some("meu"));
        settings.forget_wallpaper("meu");
        assert!(settings.profiles().iter().all(|p| p.page.wallpaper_id.is_none()));
    }

    #[test]
    fn one_bad_value_does_not_lose_the_others() {
        let page = PageSettings::from_value(&json!({
            "city": "Recife", "clock": "sim", "opacity": 0, "infoBottom": 999, "latitude": -200,
            "template": "outro", "panelGroups": ["system", "xx", "cpu", "cpu"]
        }));
        assert_eq!(page.city, "Recife");
        assert!(page.clock);
        assert_eq!((page.opacity, page.info_bottom, page.latitude), (0.2, 240, -90.0));
        assert_eq!(page.template, "sky");
        assert_eq!(page.panel_groups, [MetricGroup::Cpu, MetricGroup::System]);
    }

    #[test]
    fn reads_the_page_settings_of_the_mac() {
        let mac = fixture("context-full")["settings"].clone();
        let page = PageSettings::from_value(&mac);
        assert_eq!(crate::testing::normalized(serde_json::to_value(page).unwrap()), crate::testing::normalized(mac));
    }

    #[test]
    fn a_renamed_calendar_stays_in_the_profiles() {
        let mut settings = Settings::from_value(&json!({
            "calendars": [{ "id": "1", "name": "Casa", "url": "https://a.com", "color": "#fff" }, { "id": "sem nome" }],
            "profiles": [{ "id": "default", "meeting": { "action": "pause", "calendars": ["Outro", "Casa"] } }],
            "profileSchedule": { "holidayCalendar": "Casa" },
        }));
        assert_eq!(settings.calendars.len(), 1);
        settings.save_calendar(CalendarSource { name: "Família".into(), ..settings.calendars[0].clone() });
        settings.save_calendar(CalendarSource { id: "2".into(), name: "Trabalho".into(), url: String::new(), color: String::new() });
        let names: Vec<_> = settings.calendars.iter().map(|c| c.name.as_str()).collect();
        assert_eq!(names, ["Família", "Trabalho"]);
        assert_eq!(settings.profiles()[0].meeting.calendars, ["Outro", "Família"]);
        assert_eq!(settings.schedule.holiday_calendar.as_deref(), Some("Família"));
        assert!(settings.schedule.wants_calendar(&settings.profiles()));
        assert_eq!(Settings::from_value(&settings.to_value().unwrap()).calendars, settings.calendars);
    }

    #[test]
    fn a_fixed_screen_keeps_its_profile_when_the_active_changes() {
        let mut settings = Settings::default();
        let tv = settings.create_profile("TV", "star", "red", None);
        let work = settings.create_profile("Trabalho", "star", "blue", None);
        settings.edit_profile(&tv, |p| {
            p.page.wallpaper_id = Some("ceu-mar".into());
            p.urls.insert("A".into(), "https://tv.test".into());
        });
        settings.pages.profiles.insert("A".into(), tv.clone());
        settings.activate(&work);

        assert_eq!((settings.profile_on("A"), settings.profile_on("B")), (tv.as_str(), work.as_str()));
        let (fixed, free) = (settings.for_screen("A"), settings.for_screen("B"));
        assert_eq!((fixed.pages.url("A"), fixed.page.wallpaper_id.as_deref()), (Some("https://tv.test"), Some("ceu-mar")));
        assert_eq!((free.pages.url("B"), free.page.wallpaper_id.as_deref()), (None, None));

        assert_eq!(settings.widgets_blocked("A", Some(&work)), Some(Blocked::Profile { name: "TV".into() }));
        assert_eq!((settings.widgets_blocked("A", None), settings.widgets_blocked("B", None)), (Some(Blocked::Url), None));
        assert_eq!((settings.shown_on("A"), settings.shown_on("B")), (ContentKind::Site, ContentKind::Wallpaper));
        settings.delete_profile(&tv);
        assert!(settings.pages.profiles.is_empty());
        assert_eq!(settings.profile_on("A"), work);
    }

    #[test]
    fn the_content_decides_what_the_screen_shows() {
        let value = json!({
            "defaultURL": "https://padrao.test",
            "contents": { "A": { "kind": "wallpaper" }, "B": { "kind": "media", "media": ["/fotos"] }, "C": { "kind": "none" }, "D": { "kind": "futuro" } },
        });
        let settings = Settings::from_value(&value);
        let urls: Vec<_> = ["A", "B", "C", "D", "E"].map(|id| settings.pages.url(id)).into();
        assert_eq!(urls, [None, None, None, None, Some("https://padrao.test")]);
        assert!(settings.pages.is_empty("C") && !settings.pages.is_empty("D"));
        let page = settings.for_screen("B").page;
        assert_eq!(page.wallpaper_id.as_deref(), Some(media_files::WALLPAPER.0));
        assert_eq!(page.wallpaper_options.unwrap()[media_files::WALLPAPER.1], json!(["/fotos"]));
        assert_eq!(settings.page.wallpaper_id, None);
        assert_eq!(Settings::from_value(&settings.to_value().unwrap()).pages, settings.pages);
    }

    #[test]
    fn the_backup_takes_fixed_profiles_and_new_screens_inherit_them() {
        let mut settings = Settings::default();
        let tv = settings.create_profile("TV", "star", "red", None);
        settings.pages.profiles.insert("A".into(), tv.clone());
        settings.pages.aliases.insert("A".into(), "Sala".into());
        settings.edit_profile(&tv, |p| _ = p.contents.insert("A".into(), crate::profiles::ScreenContent { kind: ContentKind::None, media: vec![] }));
        let backup = settings.backup_profiles(&[BackupScreen { id: "A".into(), name: "LG".into() }]);
        let mut other = Settings::default();
        other.restore_profiles(backup, &["nova".into()]);
        assert_eq!(other.profile_on("nova"), tv);
        assert!(other.for_screen("nova").pages.is_empty("nova"));
        // O apelido é do monitor, não passa para outro.
        assert_eq!(other.pages.aliases.keys().collect::<Vec<_>>(), ["A"]);
    }
}
