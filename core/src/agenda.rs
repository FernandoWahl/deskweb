//! Eventos da agenda, no formato que a página e as regras de reunião usam (Agenda.swift).

use crate::http::{FetchError, Http, Request};
use crate::ics::{Calendar, Event};
use jiff::{ToSpan, ZonedDateTime};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use url::Url;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AgendaEvent {
    pub id: String,
    pub title: String,
    /// Milissegundos desde 1970, como as datas do JavaScript.
    pub start: f64,
    pub end: f64,
    pub all_day: bool,
    /// Nome do calendário.
    pub calendar: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub location: Option<String>,
    /// Evento "livre" não conta como reunião.
    pub busy: bool,
    /// Link da chamada (Meet, Zoom, Teams, Webex…).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub meeting: Option<String>,
}

/// `context.calendar`. No Windows não há permissão a pedir: ligada, a agenda chega.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct CalendarFeed {
    pub access: &'static str,
    pub events: Vec<AgendaEvent>,
}

/// Um calendário publicado em um endereço `.ics`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CalendarSource {
    pub id: String,
    pub name: String,
    pub url: String,
    /// `#rrggbb`
    pub color: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Problem {
    Address,
    Fetch(FetchError),
    Status(u16),
    /// A resposta não é um calendário.
    Format,
}

/// Contando hoje.
const DAYS: i64 = 7;
const MOST_EVENTS: usize = 100;
/// O endereço de uma chamada termina com um destes.
const MEETING_HOSTS: [&str; 11] = [
    "meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "meet.jit.si", "chime.aws",
    "around.co", "facetime.apple.com",
];

impl CalendarFeed {
    pub fn new(on: bool, events: &[AgendaEvent]) -> Self {
        if on { Self { access: "granted", events: events.to_vec() } } else { Self { access: "off", events: Vec::new() } }
    }
}

impl CalendarSource {
    /// `webcal://` é https com outro nome.
    pub fn address(&self) -> Option<String> {
        let text = self.url.trim();
        let text = text.strip_prefix("webcal://").map_or(text.to_owned(), |rest| format!("https://{rest}"));
        let url = Url::parse(&text).ok()?;
        (matches!(url.scheme(), "http" | "https") && url.host_str().is_some()).then_some(text)
    }

    pub fn host(&self) -> Option<String> {
        Url::parse(&self.address()?).ok()?.host_str().map(str::to_owned)
    }

    /// Nome dentro do arquivo e os eventos de hoje até 7 dias.
    pub fn read(&self, http: &dyn Http, now: &ZonedDateTime) -> Result<(Option<String>, Vec<AgendaEvent>), Problem> {
        let request = Request::get(self.address().ok_or(Problem::Address)?).header("Accept", "text/calendar");
        let response = http.send(&request).map_err(Problem::Fetch)?;
        if !(200..300).contains(&response.status) {
            return Err(Problem::Status(response.status));
        }
        let calendar = Calendar::parse(&String::from_utf8_lossy(&response.body), now.time_zone().clone()).ok_or(Problem::Format)?;
        let today = now.start_of_day().map_err(|_| Problem::Format)?;
        let end = today.checked_add(DAYS.days()).map_err(|_| Problem::Format)?;
        let events = calendar.events(today.timestamp(), end.timestamp());
        Ok((calendar.name(), events.into_iter().map(|event| self.event(event)).collect()))
    }

    fn event(&self, event: Event) -> AgendaEvent {
        AgendaEvent {
            meeting: meeting_link(&event),
            id: event.uid,
            title: event.title,
            start: event.start.as_millisecond() as f64,
            end: event.end.as_millisecond() as f64,
            all_day: event.all_day,
            calendar: self.name.clone(),
            color: Some(self.color.clone()),
            location: event.location,
            busy: event.busy,
        }
    }
}

/// O primeiro link de chamada nos endereços do evento, no local e na descrição, nessa ordem.
fn meeting_link(event: &Event) -> Option<String> {
    let texts = event.links.iter().chain(&event.location).chain(&event.description);
    let words = texts.flat_map(|text| text.split(|c: char| c.is_whitespace() || "<>\"'()[]".contains(c)));
    let is_meeting = |word: &&str| {
        let url = Url::parse(word).ok().filter(|url| matches!(url.scheme(), "http" | "https"));
        let host = url.as_ref().and_then(Url::host_str).unwrap_or_default();
        MEETING_HOSTS.iter().any(|known| host == *known || host.strip_suffix(known).is_some_and(|rest| rest.ends_with('.')))
    };
    words.map(|word| word.trim_end_matches(['.', ',', ';'])).find(is_meeting).map(str::to_owned)
}

/// Por início; no mesmo horário, os de dia inteiro primeiro e depois por título. Sem repetidos.
pub fn sorted(mut events: Vec<AgendaEvent>) -> Vec<AgendaEvent> {
    events.sort_by(|a, b| {
        let title = || a.title.to_lowercase().cmp(&b.title.to_lowercase());
        a.start.total_cmp(&b.start).then(b.all_day.cmp(&a.all_day)).then_with(title)
    });
    let mut seen = HashSet::new();
    events.retain(|event| seen.insert((event.id.clone(), event.start.to_bits())));
    events.truncate(MOST_EVENTS);
    events
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::http::Response;

    struct Fixed(u16, &'static str);

    impl Http for Fixed {
        fn send(&self, request: &Request) -> Result<Response, FetchError> {
            assert_eq!(request.url, "https://a.com/b.ics");
            Ok(Response { status: self.0, body: self.1.into(), ..Response::default() })
        }
    }

    fn read(status: u16, body: &'static str) -> Result<(Option<String>, Vec<AgendaEvent>), Problem> {
        let source = CalendarSource { id: "1".into(), name: "Casa".into(), url: "webcal://a.com/b.ics".into(), color: "#ff0000".into() };
        source.read(&Fixed(status, body), &jiff::civil::date(2026, 12, 24).at(15, 0, 0, 0).to_zoned_datetime(jiff::tz::TimeZone::UTC).unwrap())
    }

    #[test]
    fn a_published_calendar_becomes_the_agenda() {
        let body = "BEGIN:VCALENDAR\nX-WR-CALNAME:Família\nBEGIN:VEVENT\nUID:e\nSUMMARY:Ceia\nDTSTART:20261224T210000Z\nDTEND:20261224T230000Z\nDESCRIPTION:Entre em <https://us02web.zoom.us/j/1>.\nEND:VEVENT\nBEGIN:VEVENT\nUID:f\nDTSTART:20261231T000000Z\nEND:VEVENT\nEND:VCALENDAR";
        let (name, events) = read(200, body).unwrap();
        assert_eq!((name.as_deref(), events.len()), (Some("Família"), 1));
        assert_eq!((events[0].calendar.as_str(), events[0].meeting.as_deref()), ("Casa", Some("https://us02web.zoom.us/j/1")));
        assert_eq!(events[0].end - events[0].start, 7_200_000.0);
        assert_eq!(read(404, ""), Err(Problem::Status(404)));
        assert_eq!(read(200, "<html>"), Err(Problem::Format));
    }

    #[test]
    fn a_lookalike_host_is_not_a_meeting() {
        let event = |text: &str| Event {
            uid: String::new(), title: String::new(), start: Default::default(), end: Default::default(), all_day: false, busy: true,
            location: Some(text.into()), description: None, links: Vec::new(),
        };
        assert_eq!(meeting_link(&event("https://evilzoom.us/j")), None);
        assert_eq!(meeting_link(&event("Sala (https://zoom.us/j/2)")).as_deref(), Some("https://zoom.us/j/2"));
    }

    #[test]
    fn events_are_in_order_without_repeats() {
        let event = |id: &str, title: &str, start: f64, all_day: bool| AgendaEvent {
            id: id.into(), title: title.into(), start, end: start, all_day, calendar: String::new(), color: None, location: None, busy: true, meeting: None,
        };
        let list = sorted(vec![event("1", "b", 2.0, false), event("2", "A", 2.0, false), event("3", "z", 2.0, true), event("1", "b", 2.0, false), event("1", "b", 1.0, false)]);
        assert_eq!(list.iter().map(|e| e.title.as_str()).collect::<Vec<_>>(), ["b", "z", "A", "b"]);
    }
}
