//! Troca de perfil sozinha, por Wi-Fi e horário, e o que cada perfil faz durante uma reunião (ProfileAutomation.swift).
//! Nada aqui lê o relógio, a rede ou a agenda: quem chama informa.

use crate::agenda::AgendaEvent;
use crate::profiles::{MeetingAction, Profile, new_id};
use crate::settings::read;
use jiff::civil::Date;
use jiff::{ToSpan, ZonedDateTime};
use serde::Serialize;
use serde_json::Value;

const DAY: i64 = 24 * 60;
/// Eventos separados por até isto contam como a mesma reunião.
const MEETING_GAP: f64 = 60_000.0;

/// "seg a sex, 9h às 18h → Trabalho"
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ScheduleRule {
    pub id: String,
    #[serde(rename = "profileID")]
    pub profile_id: String,
    /// 1 = domingo … 7 = sábado; é o dia em que a regra começa.
    pub weekdays: Vec<i8>,
    /// Minutos desde 00:00. Fim antes do começo atravessa a meia-noite.
    pub start: i64,
    pub end: i64,
    pub skip_holidays: bool,
}

impl ScheduleRule {
    fn from_value(value: &Value) -> Self {
        let mut weekdays: Vec<i8> = read(value, "weekdays").unwrap_or_else(|| vec![2, 3, 4, 5, 6]);
        weekdays.retain(|day| (1..=7).contains(day));
        Self {
            id: read(value, "id").unwrap_or_else(new_id),
            profile_id: read(value, "profileID").unwrap_or_else(|| Profile::DEFAULT_ID.into()),
            weekdays,
            start: read(value, "start").unwrap_or(9 * 60).clamp(0, DAY - 1),
            end: read(value, "end").unwrap_or(18 * 60).clamp(0, DAY),
            skip_holidays: read(value, "skipHolidays").unwrap_or(false),
        }
    }

    fn length(&self) -> i64 {
        match (self.end - self.start).rem_euclid(DAY) {
            0 => DAY,
            length => length,
        }
    }

    /// Trechos da semana, em minutos desde domingo 00:00.
    fn spans(&self) -> impl Iterator<Item = (i64, i64)> {
        const WEEK: i64 = 7 * DAY;
        self.weekdays.iter().flat_map(|day| {
            let start = (i64::from(*day) - 1) * DAY + self.start;
            let end = start + self.length();
            [(start, end.min(WEEK)), (0, end - WEEK)].into_iter().filter(|(start, end)| start < end)
        })
    }

    fn meets(&self, other: &Self) -> bool {
        self.spans().any(|(start, end)| other.spans().any(|(s, e)| start < e && s < end))
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct WifiRule {
    pub id: String,
    pub ssid: String,
    #[serde(rename = "profileID")]
    pub profile_id: String,
}

/// Ajustes › Perfis › Trocar o perfil sozinho.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ProfileSchedule {
    pub enabled: bool,
    /// Vêm antes das de horário; vale a primeira com a rede conectada.
    pub wifi_rules: Vec<WifiRule>,
    pub rules: Vec<ScheduleRule>,
    /// Fora de toda regra.
    pub fallback_profile: String,
    /// Nome do calendário com os feriados, para "Pular feriados".
    #[serde(skip_serializing_if = "Option::is_none")]
    pub holiday_calendar: Option<String>,
}

/// A regra perde para outra num trecho em comum.
#[derive(Debug, PartialEq, Eq, Serialize)]
pub struct Overlap {
    pub loser: String,
    pub winner: String,
}

impl ProfileSchedule {
    pub fn from_value(value: &Value) -> Self {
        let list = |key: &str| value[key].as_array().into_iter().flatten();
        let wifi = |rule: &Value| {
            Some(WifiRule { id: read(rule, "id")?, ssid: read(rule, "ssid")?, profile_id: read(rule, "profileID")? })
        };
        Self {
            enabled: read(value, "enabled").unwrap_or(false),
            wifi_rules: list("wifiRules").filter_map(wifi).collect(),
            rules: list("rules").map(ScheduleRule::from_value).collect(),
            fallback_profile: read(value, "fallbackProfile").unwrap_or_else(|| Profile::DEFAULT_ID.into()),
            holiday_calendar: read(value, "holidayCalendar"),
        }
    }

    /// Tira tudo o que aponta para um perfil apagado.
    pub fn forget(&mut self, profile: &str) {
        self.rules.retain(|r| r.profile_id != profile);
        self.wifi_rules.retain(|r| r.profile_id != profile);
        if self.fallback_profile == profile {
            self.fallback_profile = Profile::DEFAULT_ID.into();
        }
    }

    pub fn wants_wifi(&self) -> bool {
        self.enabled && !self.wifi_rules.is_empty()
    }

    /// Reuniões ou feriados dependem da agenda.
    pub fn wants_calendar(&self, profiles: &[Profile]) -> bool {
        let skips_holidays = self.enabled && self.holiday_calendar.is_some() && self.rules.iter().any(|r| r.skip_holidays);
        skips_holidays || profiles.iter().any(|p| p.meeting.action != MeetingAction::None)
    }

    fn wifi_rule(&self, ssid: Option<&str>) -> Option<&WifiRule> {
        let ssid = ssid.filter(|s| self.enabled && !s.is_empty())?;
        self.wifi_rules.iter().find(|r| r.ssid == ssid)
    }

    /// A regra de horário que vale agora e quando ela termina: a mais curta; empatando, a de cima.
    fn rule(&self, now: &ZonedDateTime, events: &[AgendaEvent]) -> Option<(&ScheduleRule, ZonedDateTime)> {
        let active = self.rules.iter().filter(|_| self.enabled).filter_map(|rule| {
            // Começou hoje, ou ontem atravessando a meia-noite.
            [now.date(), now.date().yesterday().ok()?].into_iter().find_map(|day| {
                let weekday = day.weekday().to_sunday_one_offset();
                if !rule.weekdays.contains(&weekday) || (rule.skip_holidays && self.is_holiday(day, now, events)) {
                    return None;
                }
                let until = minutes_into(day, rule.start + rule.length(), now)?;
                (minutes_into(day, rule.start, now)? <= *now && *now < until).then_some((rule, until))
            })
        });
        active.min_by_key(|(rule, _)| rule.length())
    }

    /// O trecho em que estamos. Uma escolha da pessoa vale até ele mudar.
    pub fn stretch(&self, now: &ZonedDateTime, ssid: Option<&str>, events: &[AgendaEvent]) -> String {
        if !self.enabled {
            return "off".into();
        }
        if let Some(wifi) = self.wifi_rule(ssid) {
            return format!("wifi:{}", wifi.id);
        }
        match self.rule(now, events) {
            Some((rule, until)) => format!("{}@{}", rule.id, until.timestamp().as_second()),
            None => "fallback".into(),
        }
    }

    pub fn overlaps(&self) -> Vec<Overlap> {
        let mut found = Vec::new();
        for (index, a) in self.rules.iter().enumerate() {
            for b in self.rules[index + 1..].iter().filter(|b| a.meets(b)) {
                let (winner, loser) = if b.length() < a.length() { (b, a) } else { (a, b) };
                found.push(Overlap { loser: loser.id.clone(), winner: winner.id.clone() });
            }
        }
        found
    }

    /// Há evento de dia inteiro no calendário de feriados?
    fn is_holiday(&self, day: Date, now: &ZonedDateTime, events: &[AgendaEvent]) -> bool {
        let Some(calendar) = self.holiday_calendar.as_deref().filter(|c| !c.is_empty()) else { return false };
        let Ok(noon) = day.at(12, 0, 0, 0).to_zoned_datetime(now.time_zone().clone()) else { return false };
        let noon = noon.timestamp().as_millisecond() as f64;
        events.iter().any(|e| e.all_day && e.calendar == calendar && e.start <= noon && noon < e.end)
    }
}

/// A escolha da pessoa por cima das regras. Feita durante uma reunião, também desliga os efeitos dela até acabar.
#[derive(Clone, Debug, PartialEq)]
pub struct Manual {
    pub profile: String,
    pub stretch: String,
    pub meeting_until: Option<f64>,
}

/// Por que o perfil ativo é o que é.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
pub enum Reason {
    #[default]
    Manual,
    Wifi { ssid: String },
    /// `until` em milissegundos; `start` e `end`, os da regra.
    Rule { until: f64, start: i64, end: i64, weekdays: Vec<i8> },
    Fallback,
    Meeting { until: f64 },
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Decision {
    pub profile: String,
    pub calm: bool,
    pub pause: bool,
    pub reason: Reason,
}

fn millis(time: &ZonedDateTime) -> f64 {
    time.timestamp().as_millisecond() as f64
}

/// O que se sabe na hora de decidir.
#[derive(Clone, Copy)]
pub struct Moment<'a> {
    pub now: &'a ZonedDateTime,
    pub ssid: Option<&'a str>,
    pub events: &'a [AgendaEvent],
}

/// O perfil e os efeitos que valem agora. `current` continua quando nada manda trocar.
pub fn decide(schedule: &ProfileSchedule, profiles: &[Profile], current: &str, manual: Option<&Manual>, at: &Moment) -> Decision {
    let find = |id: &str| profiles.iter().find(|p| p.id == id);
    let manual = manual.filter(|m| find(&m.profile).is_some() && m.stretch == schedule.stretch(at.now, at.ssid, at.events));
    let wifi = schedule.wifi_rule(at.ssid).filter(|r| find(&r.profile_id).is_some());
    let rule = schedule.rule(at.now, at.events).filter(|(r, _)| find(&r.profile_id).is_some());
    let (base, reason) = if let Some(manual) = manual {
        (manual.profile.as_str(), Reason::Manual)
    } else if let Some(wifi) = wifi {
        (wifi.profile_id.as_str(), Reason::Wifi { ssid: wifi.ssid.clone() })
    } else if let Some((rule, until)) = &rule {
        (
            rule.profile_id.as_str(),
            Reason::Rule { until: millis(until), start: rule.start, end: rule.end, weekdays: rule.weekdays.clone() },
        )
    } else if schedule.enabled && find(&schedule.fallback_profile).is_some() {
        (schedule.fallback_profile.as_str(), Reason::Fallback)
    } else {
        (find(current).map_or(Profile::DEFAULT_ID, |p| &p.id), Reason::Manual)
    };

    let plain = Decision { profile: base.into(), reason, ..Decision::default() };
    let now = at.now.timestamp().as_millisecond() as f64;
    let Some(settings) = find(base).map(|p| &p.meeting).filter(|m| m.action != MeetingAction::None) else { return plain };
    let dismissed = manual.and_then(|m| m.meeting_until).is_some_and(|until| now < until);
    let Some(until) = meeting_end(now, at.events, &settings.calendars).filter(|_| !dismissed) else { return plain };
    let reason = Reason::Meeting { until };
    match settings.action {
        MeetingAction::None => plain,
        MeetingAction::Calm => Decision { calm: true, reason, ..plain },
        MeetingAction::Pause => Decision { pause: true, reason, ..plain },
        // O "durante reuniões" do destino não vale aqui: nada de cadeia nem ciclo.
        MeetingAction::SwitchProfile => match settings.target_profile.as_deref().filter(|t| *t != base && find(t).is_some()) {
            Some(target) => Decision { profile: target.into(), reason, ..plain },
            None => plain,
        },
    }
}

/// A partir de `at` (ms), vale `profile`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Step {
    pub at: f64,
    pub profile: String,
    /// `kind` de `Reason`.
    pub kind: &'static str,
}

/// Uma troca que aconteceu com o app aberto.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Switch {
    pub at: f64,
    pub profile: String,
    pub from: String,
    pub kind: &'static str,
}

/// O que as regras e a agenda conhecida vão fazer.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Plan {
    pub next: Vec<Step>,
    /// O dia de hoje pelas regras, desde 00:00, sem a escolha da pessoa.
    pub day: Vec<Step>,
    /// Até quando vale a escolha da pessoa, se alguma regra a termina.
    pub chosen_until: Option<f64>,
}

impl Reason {
    /// O nome com que ele vai para a página.
    pub fn kind(&self) -> &'static str {
        match self {
            Self::Manual => "manual",
            Self::Wifi { .. } => "wifi",
            Self::Rule { .. } => "rule",
            Self::Fallback => "fallback",
            Self::Meeting { .. } => "meeting",
        }
    }
}

/// As próximas trocas (até 8 dias) e o dia de hoje: repete a decisão em cada instante em que uma regra ou reunião começa
/// ou termina, com o Wi-Fi de agora.
pub fn plan(schedule: &ProfileSchedule, profiles: &[Profile], current: &str, manual: Option<&Manual>, at: &Moment) -> Plan {
    let midnight = |days: i64| at.now.date().checked_add(days.days()).ok()?.to_zoned_datetime(at.now.time_zone().clone()).ok();
    let (Some(today), Some(tomorrow), Some(horizon)) = (midnight(0), midnight(1), midnight(8)) else { return Plan::default() };

    let mut marks: Vec<ZonedDateTime> = Vec::new();
    for rule in schedule.rules.iter().filter(|_| schedule.enabled) {
        for day in (-1..=8).filter_map(|days: i64| at.now.date().checked_add(days.days()).ok()) {
            if rule.weekdays.contains(&day.weekday().to_sunday_one_offset()) {
                marks.extend([rule.start, rule.start + rule.length()].iter().filter_map(|m| minutes_into(day, *m, at.now)));
            }
        }
    }
    if profiles.iter().any(|p| p.meeting.action == MeetingAction::SwitchProfile) {
        let instants = at.events.iter().filter(|e| e.busy && !e.all_day).flat_map(|e| [e.start, e.end]);
        marks.extend(instants.filter_map(|ms| Some(jiff::Timestamp::from_millisecond(ms as i64).ok()?.to_zoned_datetime(at.now.time_zone().clone()))));
    }
    marks.sort();
    marks.dedup();

    let mut plan = Plan::default();
    let mut steps = |start: &ZonedDateTime, end: &ZonedDateTime, mut manual: Option<&Manual>, limit: usize| {
        let first = decide(schedule, profiles, current, manual, &Moment { now: start, ..*at });
        let mut found = vec![Step { at: millis(start), kind: first.reason.kind(), profile: first.profile }];
        for time in marks.iter().filter(|t| *t > start && *t < end) {
            if found.len() > limit {
                break;
            }
            // Como no app: a escolha que deixou de valer é esquecida.
            if manual.is_some_and(|m| m.stretch != schedule.stretch(time, at.ssid, at.events)) {
                manual = None;
                plan.chosen_until = Some(millis(time));
            }
            let last = &found[found.len() - 1].profile;
            let decision = decide(schedule, profiles, last, manual, &Moment { now: time, ..*at });
            if decision.profile != *last {
                found.push(Step { at: millis(time), kind: decision.reason.kind(), profile: decision.profile });
            }
        }
        found
    };
    let day = steps(&today, &tomorrow, None, usize::MAX);
    let next = steps(at.now, &horizon, manual, 5).split_off(1);
    Plan { day, next, ..plan }
}

/// O instante a tantos minutos da meia-noite do dia.
pub(crate) fn minutes_into(day: Date, minutes: i64, now: &ZonedDateTime) -> Option<ZonedDateTime> {
    day.to_datetime(jiff::civil::Time::midnight()).checked_add(minutes.minutes()).ok()?.to_zoned_datetime(now.time_zone().clone()).ok()
}

/// Fim da reunião que está valendo, contando as coladas nela. Dia inteiro e "livre" não contam.
fn meeting_end(now: f64, events: &[AgendaEvent], calendars: &[String]) -> Option<f64> {
    let busy = || events.iter().filter(|e| !e.all_day && e.busy && (calendars.is_empty() || calendars.contains(&e.calendar)));
    let latest = |from: f64| busy().filter(|e| e.start <= from && e.end > now).map(|e| e.end).reduce(f64::max);
    let mut end = latest(now)?;
    while let Some(next) = latest(end + MEETING_GAP).filter(|next| *next > end) {
        end = next;
    }
    Some(end)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    /// 21/12/2026 é uma segunda-feira.
    fn at(day: i8, hour: i8, minute: i8) -> ZonedDateTime {
        jiff::civil::date(2026, 12, day).at(hour, minute, 0, 0).to_zoned_datetime(jiff::tz::TimeZone::UTC).unwrap()
    }

    fn ms(time: ZonedDateTime) -> f64 {
        time.timestamp().as_millisecond() as f64
    }

    fn schedule() -> ProfileSchedule {
        ProfileSchedule::from_value(&json!({
            "enabled": true, "holidayCalendar": "Feriados",
            "wifiRules": [{ "id": "w", "ssid": "Escritório", "profileID": "foco" }],
            "rules": [
                { "id": "trabalho", "profileID": "trabalho", "start": 540, "end": 1080, "skipHolidays": true },
                { "id": "almoco", "profileID": "default", "start": 720, "end": 780 },
                { "id": "noite", "profileID": "foco", "weekdays": [1], "start": 1320, "end": 360 },
            ]
        }))
    }

    fn profiles(meeting: Value) -> Vec<Profile> {
        ["default", "trabalho", "foco"]
            .map(|id| Profile::from_value(&json!({ "id": id, "meeting": if id == "trabalho" { meeting.clone() } else { json!({}) } })).unwrap())
            .into()
    }

    fn event(calendar: &str, start: ZonedDateTime, end: ZonedDateTime, all_day: bool, busy: bool) -> AgendaEvent {
        AgendaEvent {
            id: "e".into(), title: "Reunião".into(), start: ms(start), end: ms(end), all_day,
            calendar: calendar.into(), color: None, location: None, busy, meeting: None,
        }
    }

    fn profile(now: &ZonedDateTime, ssid: Option<&str>, events: &[AgendaEvent]) -> String {
        decide(&schedule(), &profiles(json!({})), "default", None, &Moment { now, ssid, events }).profile
    }

    #[test]
    fn the_shortest_rule_wins_and_nights_cross_midnight() {
        assert_eq!(profile(&at(21, 10, 0), None, &[]), "trabalho");
        assert_eq!(profile(&at(21, 12, 30), None, &[]), "default");
        assert_eq!(profile(&at(21, 18, 0), None, &[]), "default");
        assert_eq!(profile(&at(20, 23, 0), None, &[]), "foco", "domingo à noite");
        assert_eq!(profile(&at(21, 5, 59), None, &[]), "foco", "segunda de madrugada");
        assert_eq!(profile(&at(21, 23, 0), None, &[]), "default", "segunda à noite");
    }

    #[test]
    fn wifi_beats_time_and_holidays_are_skipped() {
        assert_eq!(profile(&at(21, 10, 0), Some("Escritório"), &[]), "foco");
        assert_eq!(profile(&at(21, 10, 0), Some("Casa"), &[]), "trabalho");
        let holiday = event("Feriados", at(21, 0, 0), at(22, 0, 0), true, false);
        assert_eq!(profile(&at(21, 10, 0), None, &[holiday]), "default");
    }

    #[test]
    fn a_choice_lasts_until_the_stretch_changes() {
        let (schedule, profiles) = (schedule(), profiles(json!({})));
        let manual = Manual { profile: "foco".into(), stretch: schedule.stretch(&at(21, 10, 0), None, &[]), meeting_until: None };
        let choose = |now: ZonedDateTime| decide(&schedule, &profiles, "foco", Some(&manual), &Moment { now: &now, ssid: None, events: &[] });
        assert_eq!((choose(at(21, 11, 59)).profile.as_str(), choose(at(21, 11, 59)).reason), ("foco", Reason::Manual));
        assert_eq!(choose(at(21, 12, 0)).profile, "default");
    }

    #[test]
    fn meetings_follow_the_profile_and_glue_together() {
        let events = [
            event("Trabalho", at(21, 9, 0), at(21, 10, 0), false, true),
            event("Trabalho", at(21, 10, 1), at(21, 10, 30), false, true),
            event("Trabalho", at(21, 14, 0), at(21, 15, 0), false, false),
        ];
        let now = at(21, 9, 30);
        let run = |meeting: Value, manual: Option<&Manual>, now: &ZonedDateTime| {
            decide(&schedule(), &profiles(meeting), "trabalho", manual, &Moment { now, ssid: None, events: &events })
        };
        let until = ms(at(21, 10, 30));
        let calm = run(json!({ "action": "calm" }), None, &now);
        assert_eq!((calm.calm, calm.reason), (true, Reason::Meeting { until }));
        assert!(run(json!({ "action": "pause" }), None, &now).pause);
        assert_eq!(run(json!({ "action": "switchProfile", "targetProfile": "foco" }), None, &now).profile, "foco");
        assert_eq!(run(json!({ "action": "switchProfile", "targetProfile": "sumiu" }), None, &now).profile, "trabalho");
        assert!(!run(json!({ "action": "pause", "calendars": ["Pessoal"] }), None, &now).pause);
        assert!(!run(json!({ "action": "pause" }), None, &at(21, 14, 30)).pause, "evento livre");
        let manual = Manual { profile: "trabalho".into(), stretch: schedule().stretch(&now, None, &[]), meeting_until: Some(until) };
        assert!(!run(json!({ "action": "pause" }), Some(&manual), &now).pause);
    }

    #[test]
    fn off_keeps_the_current_profile() {
        let off = ProfileSchedule { enabled: false, ..schedule() };
        let moment = Moment { now: &at(21, 10, 0), ssid: Some("Escritório"), events: &[] };
        assert_eq!(decide(&off, &profiles(json!({})), "foco", None, &moment).profile, "foco");
        assert_eq!(decide(&off, &profiles(json!({})), "sumiu", None, &moment).profile, "default");
    }

    /// As mesmas situações de ProfileAutomationTests.swift.
    #[test]
    fn the_plan_follows_rules_and_meetings_and_forgets_the_choice() {
        let steps = |found: &[Step]| -> Vec<String> {
            let minutes = |at: f64| (at - ms(self::at(21, 0, 0))) as i64 / 60_000;
            found.iter().map(|s| format!("{}d{}h {} {}", minutes(s.at) / DAY, minutes(s.at) % DAY / 60, s.profile, s.kind)).collect()
        };
        let mut schedule = schedule();
        schedule.rules.retain(|r| r.id == "trabalho");
        let people = profiles(json!({ "action": "switchProfile", "targetProfile": "foco" }));
        let meeting = [event("Agenda", at(22, 10, 0), at(22, 11, 0), false, true)];
        let run = |now: ZonedDateTime, manual: Option<&Manual>, ssid: Option<&str>| {
            plan(&schedule, &people, "trabalho", manual, &Moment { now: &now, ssid, events: &meeting })
        };
        let found = run(at(21, 17, 40), None, None);
        assert_eq!(steps(&found.next), ["0d18h default fallback", "1d9h trabalho rule", "1d10h foco meeting", "1d11h trabalho rule", "1d18h default fallback"]);
        assert_eq!(steps(&found.day), ["0d0h default fallback", "0d9h trabalho rule", "0d18h default fallback"]);
        assert_eq!(found.chosen_until, None);

        let manual = Manual { profile: "foco".into(), stretch: "fallback".into(), meeting_until: None };
        let found = run(at(22, 20, 0), Some(&manual), None);
        assert_eq!(steps(&found.next)[..2], ["2d9h trabalho rule", "2d18h default fallback"]);
        assert_eq!(found.chosen_until, Some(ms(at(23, 9, 0))));

        assert_eq!(run(at(23, 10, 0), None, Some("Escritório")).next, []);
    }

    #[test]
    fn overlaps_tell_who_wins() {
        assert_eq!(schedule().overlaps(), [Overlap { loser: "trabalho".into(), winner: "almoco".into() }]);
        let mut plan = schedule();
        plan.forget("trabalho");
        assert!(plan.overlaps().is_empty() && plan.rules.len() == 2);
        assert_eq!(ProfileSchedule::from_value(&serde_json::to_value(&plan).unwrap()), plan);
    }
}
