//! Lê um calendário no formato iCalendar (RFC 5545), o que Google, Outlook e iCloud publicam em um endereço `.ics`, e
//! abre as repetições na janela pedida.

use jiff::civil::{Date, DateTime, Time, Weekday};
use jiff::tz::{Offset, TimeZone};
use jiff::{Span, Timestamp, ToSpan};
use std::collections::{BTreeMap, HashMap, HashSet};

/// Uma regra que não chega a dia nenhum não pode prender o app.
const MOST_PERIODS: usize = 50_000;

/// Um evento já no lugar: sem repetição e com as horas certas.
#[derive(Clone, Debug, PartialEq)]
pub struct Event {
    pub uid: String,
    pub title: String,
    pub start: Timestamp,
    pub end: Timestamp,
    pub all_day: bool,
    /// "Livre" não ocupa.
    pub busy: bool,
    pub location: Option<String>,
    pub description: Option<String>,
    /// Endereços próprios do evento: o dele e o da chamada.
    pub links: Vec<String>,
}

#[derive(Clone, Debug, Default)]
struct Property {
    params: HashMap<String, String>,
    value: String,
}

/// `VEVENT`, `VTIMEZONE`…: as linhas dele e o que há dentro.
#[derive(Clone, Debug, Default)]
struct Component {
    name: String,
    properties: Vec<(String, Property)>,
    children: Vec<Component>,
}

impl Component {
    fn all<'a>(&'a self, name: &'a str) -> impl Iterator<Item = &'a Property> {
        self.properties.iter().filter(move |(n, _)| n == name).map(|(_, property)| property)
    }

    fn get(&self, name: &str) -> Option<&Property> {
        self.properties.iter().find(|(n, _)| n == name).map(|(_, property)| property)
    }

    fn text(&self, name: &str) -> Option<String> {
        self.get(name).map(|p| unescape(&p.value).trim().to_owned()).filter(|text| !text.is_empty())
    }
}

/// `\n`, `\,`, `\;` e `\\`.
fn unescape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars();
    while let Some(c) = chars.next() {
        match c {
            '\\' => match chars.next() {
                Some('n' | 'N') => out.push('\n'),
                Some(other) => out.push(other),
                None => {}
            },
            c => out.push(c),
        }
    }
    out
}

/// `NOME;PARAM="valor":conteúdo`
fn property(line: &str) -> Option<(String, Property)> {
    let mut quoted = false;
    let colon = line.char_indices().find(|(_, c)| {
        quoted ^= *c == '"';
        *c == ':' && !quoted
    })?;
    let (head, value) = (&line[..colon.0], &line[colon.0 + 1..]);
    let mut parts = head.split(';');
    let name = parts.next()?.trim().to_uppercase();
    let params = parts.filter_map(|p| p.split_once('=')).map(|(k, v)| (k.to_uppercase(), v.trim_matches('"').to_owned())).collect();
    Some((name, Property { params, value: value.to_owned() }))
}

fn components(text: &str) -> Option<Component> {
    // Uma linha longa continua na seguinte, que começa com espaço.
    let joined = text.replace("\r\n", "\n").replace("\n ", "").replace("\n\t", "");
    let mut open = vec![Component::default()];
    for (name, property) in joined.lines().filter_map(property) {
        match name.as_str() {
            "BEGIN" => open.push(Component { name: property.value.trim().to_uppercase(), ..Component::default() }),
            "END" if open.len() > 1 => {
                let done = open.pop()?;
                open.last_mut()?.children.push(done);
            }
            _ => open.last_mut()?.properties.push((name, property)),
        }
    }
    // Um arquivo cortado no meio ainda vale pelo que veio.
    while open.len() > 1 {
        let done = open.pop()?;
        open.last_mut()?.children.push(done);
    }
    open.pop()?.children.into_iter().find(|c| c.name == "VCALENDAR")
}

/// `20261224T090000`, com ou sem `Z`, ou só `20261224`.
fn date_time(text: &str) -> Option<(Date, Option<Time>, bool)> {
    let text = text.trim();
    let number = |range: std::ops::Range<usize>| text.get(range).and_then(|t| t.parse::<i8>().ok());
    let date = Date::new(text.get(0..4)?.parse().ok()?, number(4..6)?, number(6..8)?).ok()?;
    if text.len() == 8 {
        return Some((date, None, false));
    }
    let time = Time::new(number(9..11)?, number(11..13)?, number(13..15).unwrap_or(0).min(59), 0).ok()?;
    Some((date, Some(time), text.ends_with('Z')))
}

/// `P1DT2H30M`, `PT15M`, `P1W`.
fn duration(text: &str) -> Option<Span> {
    let (mut span, mut digits) = (Span::new(), String::new());
    for c in text.trim_start_matches('+').strip_prefix('P')?.chars() {
        if c.is_ascii_digit() {
            digits.push(c);
            continue;
        }
        if c == 'T' {
            continue;
        }
        let count: i64 = std::mem::take(&mut digits).parse().ok()?;
        span = match c {
            'W' => span.try_weeks(count),
            'D' => span.try_days(count),
            'H' => span.try_hours(count),
            'M' => span.try_minutes(count),
            'S' => span.try_seconds(count),
            _ => return None,
        }
        .ok()?;
    }
    Some(span)
}

/// `-0300`
fn offset(text: &str) -> Option<Offset> {
    let digits = text.trim().trim_start_matches(['+', '-']);
    let part = |range: std::ops::Range<usize>| digits.get(range).and_then(|t| t.parse::<i32>().ok());
    let seconds = part(0..2)? * 3600 + part(2..4)? * 60;
    Offset::from_seconds(if text.trim().starts_with('-') { -seconds } else { seconds }).ok()
}

const WEEKDAYS: [&str; 7] = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];

fn weekday(text: &str) -> Option<Weekday> {
    let index = WEEKDAYS.iter().position(|day| *day == text)?;
    Weekday::from_sunday_zero_offset(index as i8).ok()
}

/// Fusos descritos no próprio arquivo. O Outlook usa nomes que só o Windows conhece ("E. South America Standard Time").
fn described_zone(zone: &Component) -> Option<TimeZone> {
    let latest = |name: &str| {
        let changes = zone.children.iter().filter(|c| c.name == name);
        changes.max_by_key(|c| c.get("DTSTART").and_then(|p| date_time(&p.value)).map(|(date, ..)| date))
    };
    let standard = latest("STANDARD").or_else(|| latest("DAYLIGHT"))?;
    let to = |change: &Component| change.get("TZOFFSETTO").and_then(|p| offset(&p.value));
    let base = to(standard)?;
    let summer = || {
        let daylight = latest("DAYLIGHT")?;
        // No POSIX, o sinal é o contrário: horas a somar para chegar a UTC.
        let name = |offset: Offset| {
            let seconds = -offset.seconds();
            format!("<XXX>{}{}:{:02}", if seconds < 0 { "-" } else { "" }, seconds.abs() / 3600, seconds.abs() % 3600 / 60)
        };
        let change = |change: &Component| {
            let rule = Rule::parse(&change.get("RRULE")?.value, None)?;
            let (date, time, _) = date_time(&change.get("DTSTART")?.value)?;
            let (nth, day) = *rule.days.first()?;
            let month = rule.months.first().copied().unwrap_or(date.month());
            let week = if nth < 0 { 5 } else { nth.max(1) };
            let time = time.unwrap_or_default();
            Some(format!("M{month}.{week}.{}/{}:{:02}", day.to_sunday_zero_offset(), time.hour(), time.minute()))
        };
        let text = format!("{}{},{},{}", name(base), name(to(daylight)?), change(daylight)?, change(standard)?);
        TimeZone::posix(&text).ok()
    };
    Some(summer().unwrap_or_else(|| TimeZone::fixed(base)))
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Frequency {
    Daily,
    Weekly,
    Monthly,
    Yearly,
}

/// `RRULE`. Repetições por hora, minuto ou semana do ano não existem nos calendários de gente.
#[derive(Clone, Debug)]
struct Rule {
    frequency: Frequency,
    interval: i64,
    count: Option<usize>,
    until: Option<Timestamp>,
    /// Com a posição no mês (ou no ano): 2 = segunda vez, -1 = última, 0 = todas.
    days: Vec<(i8, Weekday)>,
    month_days: Vec<i8>,
    months: Vec<i8>,
    positions: Vec<i64>,
    week_start: Weekday,
}

fn numbers<T: std::str::FromStr>(text: &str) -> Vec<T> {
    text.split(',').filter_map(|n| n.trim().parse().ok()).collect()
}

impl Rule {
    /// `zone`: o fuso do evento, para um fim sem fuso.
    fn parse(text: &str, zone: Option<&TimeZone>) -> Option<Self> {
        let fields: HashMap<String, &str> = text.split(';').filter_map(|p| p.split_once('=')).map(|(k, v)| (k.trim().to_uppercase(), v)).collect();
        let field = |name: &str| fields.get(name).copied().unwrap_or_default();
        let frequency = match field("FREQ").to_uppercase().as_str() {
            "DAILY" => Frequency::Daily,
            "WEEKLY" => Frequency::Weekly,
            "MONTHLY" => Frequency::Monthly,
            "YEARLY" => Frequency::Yearly,
            _ => return None,
        };
        let until = date_time(field("UNTIL")).and_then(|(date, time, utc)| {
            let zone = if utc { TimeZone::UTC } else { zone.cloned().unwrap_or(TimeZone::UTC) };
            let last = date.to_datetime(time.unwrap_or(Time::constant(23, 59, 59, 0)));
            last.to_zoned_datetime(zone).ok().map(|z| z.timestamp())
        });
        let day = |text: &str| {
            let text = text.trim().to_uppercase();
            let split = text.len().checked_sub(2)?;
            let nth = text.get(..split)?;
            Some((if nth.is_empty() { 0 } else { nth.parse().ok()? }, weekday(text.get(split..)?)?))
        };
        Some(Self {
            frequency,
            interval: field("INTERVAL").parse().unwrap_or(1).max(1),
            count: field("COUNT").parse().ok(),
            until,
            days: field("BYDAY").split(',').filter_map(day).collect(),
            month_days: numbers(field("BYMONTHDAY")),
            months: numbers(field("BYMONTH")),
            positions: numbers(field("BYSETPOS")),
            week_start: weekday(field("WKST")).unwrap_or(Weekday::Monday),
        })
    }

    /// Os dias do período de número `index`, em ordem; nada quando o calendário acabou.
    fn period(&self, start: Date, index: i64) -> Option<Vec<Date>> {
        let step = index.checked_mul(self.interval)?;
        let mut dates = match self.frequency {
            Frequency::Daily => {
                let day = start.checked_add(step.days()).ok()?;
                let fits = (self.days.is_empty() || self.days.iter().any(|(_, d)| *d == day.weekday())) && self.has_month_day(day);
                if fits { vec![day] } else { Vec::new() }
            }
            Frequency::Weekly => {
                let first = start.checked_sub(i64::from(start.weekday().since(self.week_start)).days()).ok()?;
                let first = first.checked_add(step.weeks()).ok()?;
                let days = (0..7).filter_map(|n| first.checked_add(n.days()).ok());
                let wanted = |day: Weekday| if self.days.is_empty() { day == start.weekday() } else { self.days.iter().any(|(_, d)| *d == day) };
                days.filter(|date| wanted(date.weekday())).collect()
            }
            Frequency::Monthly => self.in_month(start.first_of_month().checked_add(step.months()).ok()?, start),
            Frequency::Yearly => {
                let year = Date::new(start.year().checked_add(i16::try_from(step).ok()?)?, 1, 1).ok()?;
                if self.months.is_empty() && self.month_days.is_empty() && !self.days.is_empty() {
                    self.weekdays_in(year, year.days_in_year().into())
                } else {
                    let whole_year = self.months.is_empty() && !self.month_days.is_empty();
                    let months: Vec<i8> = match () {
                        () if whole_year => (1..=12).collect(),
                        () if self.months.is_empty() => vec![start.month()],
                        () => self.months.clone(),
                    };
                    months.into_iter().filter_map(|month| Date::new(year.year(), month, 1).ok()).flat_map(|m| self.in_month(m, start)).collect()
                }
            }
        };
        dates.retain(|date| self.months.is_empty() || self.months.contains(&date.month()));
        dates.sort_unstable();
        dates.dedup();
        if !self.positions.is_empty() {
            let count = dates.len() as i64;
            let at = |position: &i64| usize::try_from(if *position < 0 { count + position } else { position - 1 }).ok();
            let mut chosen: Vec<Date> = self.positions.iter().filter_map(at).filter_map(|i| dates.get(i).copied()).collect();
            chosen.sort_unstable();
            dates = chosen;
        }
        Some(dates)
    }

    fn has_month_day(&self, date: Date) -> bool {
        self.month_days.is_empty() || self.month_days.iter().any(|day| *day == date.day() || *day == date.day() - date.days_in_month() - 1)
    }

    fn in_month(&self, first: Date, start: Date) -> Vec<Date> {
        let days = first.days_in_month();
        if !self.days.is_empty() {
            let mut dates = self.weekdays_in(first, days.into());
            dates.retain(|date| self.has_month_day(*date));
            return dates;
        }
        // Dia 31 num mês de 30 não existe: aquele mês fica sem.
        let wanted = if self.month_days.is_empty() { vec![start.day()] } else { self.month_days.clone() };
        let day = |day: i8| if day < 0 { days + day + 1 } else { day };
        wanted.into_iter().filter_map(|n| Date::new(first.year(), first.month(), day(n)).ok()).collect()
    }

    /// `BYDAY` a partir de `first`, contando a posição dentro de `length` dias.
    fn weekdays_in(&self, first: Date, length: i64) -> Vec<Date> {
        let all = |day: Weekday| (0..length).filter_map(move |n| first.checked_add(n.days()).ok()).filter(move |d| d.weekday() == day);
        let pick = |(nth, day): &(i8, Weekday)| -> Vec<Date> {
            let dates: Vec<Date> = all(*day).collect();
            match *nth {
                0 => dates,
                n if n > 0 => dates.get(n as usize - 1).copied().into_iter().collect(),
                n => dates.len().checked_sub(n.unsigned_abs().into()).and_then(|i| dates.get(i).copied()).into_iter().collect(),
            }
        };
        self.days.iter().flat_map(pick).collect()
    }

    /// Cada começo, do primeiro até `end`.
    fn starts(&self, first: DateTime, zone: &TimeZone, end: Timestamp) -> Vec<Timestamp> {
        let at = |date: Date| date.to_datetime(first.time()).to_zoned_datetime(zone.clone()).ok().map(|z| z.timestamp());
        let last = self.until.unwrap_or(Timestamp::MAX);
        let mut starts = Vec::new();
        for index in 0..MOST_PERIODS {
            let Some(dates) = self.period(first.date(), index as i64) else { break };
            for date in dates.into_iter().filter(|date| *date >= first.date()) {
                let Some(start) = at(date) else { continue };
                if start >= end || start > last || self.count.is_some_and(|count| starts.len() >= count) {
                    return starts;
                }
                starts.push(start);
            }
        }
        starts
    }
}

pub struct Calendar {
    root: Component,
    zones: BTreeMap<String, TimeZone>,
    local: TimeZone,
}

impl Calendar {
    /// Nada se não for um calendário. `local`: o fuso do computador, dos eventos de dia inteiro e dos que não dizem o seu.
    pub fn parse(text: &str, local: TimeZone) -> Option<Self> {
        let root = components(text)?;
        let zones = root.children.iter().filter(|c| c.name == "VTIMEZONE");
        let zones = zones.filter_map(|zone| Some((zone.get("TZID")?.value.clone(), described_zone(zone)?))).collect();
        Some(Self { root, zones, local })
    }

    pub fn name(&self) -> Option<String> {
        self.root.text("X-WR-CALNAME").or_else(|| self.root.text("NAME"))
    }

    fn zone(&self, property: &Property, utc: bool) -> TimeZone {
        if utc {
            return TimeZone::UTC;
        }
        let Some(name) = property.params.get("TZID") else { return self.local.clone() };
        // "America/Sao_Paulo" conhece as mudanças de cada ano; a descrição do arquivo, só a regra atual.
        TimeZone::get(name).ok().or_else(|| self.zones.get(name).cloned()).unwrap_or_else(|| self.local.clone())
    }

    /// Data e hora no fuso do evento; sem hora, é um dia inteiro.
    fn moment(&self, property: &Property) -> Option<(DateTime, TimeZone, bool)> {
        self.moments(property).next()
    }

    fn moments<'a>(&'a self, property: &'a Property) -> impl Iterator<Item = (DateTime, TimeZone, bool)> + 'a {
        // RDATE pode trazer períodos ("início/fim"): vale o começo.
        let values = property.value.split(',').filter_map(|v| date_time(v.split('/').next()?));
        values.map(|(date, time, utc)| (date.to_datetime(time.unwrap_or_default()), self.zone(property, utc), time.is_none()))
    }

    fn instants(&self, event: &Component, name: &str) -> HashSet<Timestamp> {
        let moments = event.all(name).flat_map(|property| self.moments(property));
        moments.filter_map(|(at, zone, _)| at.to_zoned_datetime(zone).ok()).map(|z| z.timestamp()).collect()
    }

    /// Os eventos que tocam a janela, sem os cancelados.
    pub fn events(&self, from: Timestamp, to: Timestamp) -> Vec<Event> {
        let events = || self.root.children.iter().filter(|c| c.name == "VEVENT");
        let uid = |event: &Component| event.text("UID").unwrap_or_default();
        // Uma vez da série que mudou de hora, de nome ou foi cancelada vem num evento à parte.
        let mut moved: HashMap<String, HashSet<Timestamp>> = HashMap::new();
        for event in events().filter(|e| e.get("RECURRENCE-ID").is_some()) {
            moved.entry(uid(event)).or_default().extend(self.instants(event, "RECURRENCE-ID"));
        }
        let mut found = Vec::new();
        for event in events().filter(|e| e.text("STATUS").as_deref() != Some("CANCELLED")) {
            let Some((first, zone, all_day)) = event.get("DTSTART").and_then(|p| self.moment(p)) else { continue };
            let Ok(start) = first.to_zoned_datetime(zone.clone()) else { continue };
            let end = event.get("DTEND").and_then(|p| self.moment(p)).and_then(|(end, zone, _)| end.to_zoned_datetime(zone).ok());
            let span = event.get("DURATION").and_then(|p| duration(&p.value));
            let end = end.or_else(|| start.checked_add(span?).ok());
            let end = end.or_else(|| if all_day { start.checked_add(1.day()).ok() } else { Some(start.clone()) });
            let Some(end) = end.filter(|end| *end >= start) else { continue };
            // Em dias, para um dia inteiro continuar inteiro na mudança do horário de verão.
            let days = if all_day { first.date().until(end.date()).map(|s| s.get_days()).unwrap_or(1).max(1) } else { 0 };
            let length = end.timestamp().duration_since(start.timestamp());
            let ends = |start: Timestamp| {
                if all_day {
                    start.to_zoned_datetime(zone.clone()).checked_add(days.days()).ok().map(|z| z.timestamp())
                } else {
                    start.checked_add(length).ok()
                }
            };

            let mut starts = match event.get("RRULE").and_then(|p| Rule::parse(&p.value, Some(&zone))) {
                // Acabou antes da janela: nem abre a série.
                Some(rule) if rule.until.and_then(ends).is_some_and(|last| last < from) => Vec::new(),
                Some(rule) => rule.starts(first, &zone, to),
                None => vec![start.timestamp()],
            };
            starts.extend(self.instants(event, "RDATE"));
            let mut skipped = self.instants(event, "EXDATE");
            if event.get("RECURRENCE-ID").is_none() {
                skipped.extend(moved.get(&uid(event)).into_iter().flatten());
            }
            let links = ["X-GOOGLE-CONFERENCE", "X-MICROSOFT-SKYPETEAMSMEETINGURL", "URL"];
            let base = Event {
                uid: uid(event),
                title: event.text("SUMMARY").unwrap_or_default(),
                start: from,
                end: from,
                all_day,
                busy: event.text("TRANSP").as_deref() != Some("TRANSPARENT") && event.text("X-MICROSOFT-CDO-BUSYSTATUS").as_deref() != Some("FREE"),
                location: event.text("LOCATION"),
                description: event.text("DESCRIPTION"),
                links: links.iter().filter_map(|name| event.text(name)).collect(),
            };
            let placed = starts.into_iter().filter(|start| !skipped.contains(start)).filter_map(|start| Some((start, ends(start)?)));
            let inside = placed.filter(|(start, end)| *start < to && (*end > from || *start >= from));
            found.extend(inside.map(|(start, end)| Event { start, end, ..base.clone() }));
        }
        found
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sao_paulo() -> TimeZone {
        TimeZone::get("America/Sao_Paulo").unwrap()
    }

    fn at(text: &str) -> Timestamp {
        text.parse::<DateTime>().unwrap().to_zoned_datetime(sao_paulo()).unwrap().timestamp()
    }

    /// Eventos de 21/12/2026 (segunda) a 27/12, com as linhas dadas dentro de um VEVENT.
    fn week(lines: &str) -> Vec<Event> {
        read(&format!("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a\r\nSUMMARY:X\r\n{}\r\nEND:VEVENT\r\nEND:VCALENDAR", lines.replace('\n', "\r\n")))
    }

    fn read(text: &str) -> Vec<Event> {
        Calendar::parse(text, sao_paulo()).unwrap().events(at("2026-12-21T00:00"), at("2026-12-28T00:00"))
    }

    fn starts(lines: &str) -> Vec<String> {
        let show = |event: Event| event.start.to_zoned_datetime(sao_paulo()).strftime("%d %H:%M").to_string();
        week(lines).into_iter().map(show).collect()
    }

    #[test]
    fn reads_the_fields_of_an_event() {
        let text = "BEGIN:VCALENDAR\r\nX-WR-CALNAME:Trabalho\\, casa\r\nBEGIN:VEVENT\r\nUID:a\r\nDTSTART;TZID=\"America/Sao_Paulo\":20261221T090000\r\nDURATION:PT1H30M\r\nSUMMARY:Reunião muito\r\n  longa\r\nLOCATION:Sala 2\\nAndar 3\r\nTRANSP:TRANSPARENT\r\nX-GOOGLE-CONFERENCE:https://meet.google.com/x\r\nBEGIN:VALARM\r\nDESCRIPTION:não é do evento\r\nEND:VALARM\r\nEND:VEVENT\r\nEND:VCALENDAR";
        let calendar = Calendar::parse(text, TimeZone::UTC).unwrap();
        assert_eq!(calendar.name().as_deref(), Some("Trabalho, casa"));
        let expected = Event {
            uid: "a".into(), title: "Reunião muito longa".into(), start: at("2026-12-21T09:00"), end: at("2026-12-21T10:30"), all_day: false, busy: false,
            location: Some("Sala 2\nAndar 3".into()), description: None, links: vec!["https://meet.google.com/x".into()],
        };
        assert_eq!(read(text), [expected]);
        assert!(Calendar::parse("<html>", TimeZone::UTC).is_none());
    }

    #[test]
    fn times_follow_their_zone() {
        assert_eq!(starts("DTSTART:20261221T120000Z"), ["21 09:00"]);
        assert_eq!(starts("DTSTART:20261221T120000"), ["21 12:00"]);
        assert_eq!(starts("DTSTART;TZID=America/New_York:20261221T120000"), ["21 14:00"]);
        let all_day = &week("DTSTART;VALUE=DATE:20261225")[0];
        assert_eq!((all_day.all_day, all_day.start, all_day.end), (true, at("2026-12-25T00:00"), at("2026-12-26T00:00")));
        assert_eq!(week("DTSTART;VALUE=DATE:20261218\nDTEND;VALUE=DATE:20261221").len(), 0, "acabou no domingo");
        assert_eq!(week("DTSTART;VALUE=DATE:20261218\nDTEND;VALUE=DATE:20261222").len(), 1, "ainda vale na segunda");
    }

    #[test]
    fn outlook_zones_come_described_in_the_file() {
        let zone = |rules: &str| format!("BEGIN:VCALENDAR\nBEGIN:VTIMEZONE\nTZID:Do Outlook\n{rules}\nEND:VTIMEZONE\nBEGIN:VEVENT\nUID:a\nDTSTART;TZID=Do Outlook:20260706T100000\nRRULE:FREQ=WEEKLY\nEND:VEVENT\nEND:VCALENDAR");
        let hours = |rules: &str| {
            let calendar = Calendar::parse(&zone(rules), sao_paulo()).unwrap();
            let events = calendar.events(at("2026-07-06T00:00"), at("2027-01-01T00:00"));
            [events.first(), events.last()].map(|e| e.unwrap().start.to_zoned_datetime(TimeZone::UTC).hour())
        };
        assert_eq!(hours("BEGIN:STANDARD\nDTSTART:16010101T000000\nTZOFFSETFROM:-0300\nTZOFFSETTO:-0300\nEND:STANDARD"), [13, 13]);
        // Verão até o primeiro domingo de novembro.
        let eastern = "BEGIN:STANDARD\nDTSTART:16010101T020000\nTZOFFSETFROM:-0400\nTZOFFSETTO:-0500\nRRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=1SU;BYMONTH=11\nEND:STANDARD\nBEGIN:DAYLIGHT\nDTSTART:16010101T020000\nTZOFFSETFROM:-0500\nTZOFFSETTO:-0400\nRRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=2SU;BYMONTH=3\nEND:DAYLIGHT";
        assert_eq!(hours(eastern), [14, 15]);
    }

    #[test]
    fn repeats_by_day_and_week() {
        assert_eq!(starts("DTSTART:20200101T080000\nRRULE:FREQ=DAILY;INTERVAL=3"), ["22 08:00", "25 08:00"]);
        assert_eq!(starts("DTSTART:20261201T080000\nRRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR"), ["21 08:00", "23 08:00", "25 08:00"]);
        assert_eq!(starts("DTSTART:20261207T080000\nRRULE:FREQ=WEEKLY;INTERVAL=2"), ["21 08:00"]);
        assert_eq!(starts("DTSTART:20261214T080000\nRRULE:FREQ=WEEKLY;INTERVAL=2"), [""; 0]);
        assert_eq!(starts("DTSTART:20261221T080000\nRRULE:FREQ=DAILY;COUNT=2"), ["21 08:00", "22 08:00"]);
        assert_eq!(starts("DTSTART:20261221T080000\nRRULE:FREQ=DAILY;UNTIL=20261223T110000Z"), ["21 08:00", "22 08:00", "23 08:00"]);
        assert_eq!(starts("DTSTART:20261201T080000\nRRULE:FREQ=DAILY;UNTIL=20261210"), [""; 0]);
    }

    #[test]
    fn repeats_by_month_and_year() {
        assert_eq!(starts("DTSTART:20260123T080000\nRRULE:FREQ=MONTHLY"), ["23 08:00"]);
        assert_eq!(starts("DTSTART:20260122T080000\nRRULE:FREQ=MONTHLY;BYDAY=4TU"), ["22 08:00"]);
        assert_eq!(starts("DTSTART:20260129T080000\nRRULE:FREQ=MONTHLY;BYDAY=-1SU"), ["27 08:00"]);
        assert_eq!(starts("DTSTART:20260101T080000\nRRULE:FREQ=MONTHLY;BYMONTHDAY=-7"), ["25 08:00"]);
        // O 17º dia útil do mês.
        assert_eq!(starts("DTSTART:20260101T080000\nRRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=17"), ["23 08:00"]);
        assert_eq!(starts("DTSTART;VALUE=DATE:19901225\nRRULE:FREQ=YEARLY"), ["25 00:00"]);
        assert_eq!(starts("DTSTART;VALUE=DATE:19901126\nRRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=4TH"), [""; 0]);
        assert_eq!(starts("DTSTART:20260131T080000\nRRULE:FREQ=MONTHLY;COUNT=3"), [""; 0], "31 de janeiro, março e maio");
    }

    #[test]
    fn exceptions_leave_the_series() {
        let daily = "DTSTART;TZID=America/Sao_Paulo:20261221T080000\nRRULE:FREQ=DAILY;COUNT=4\nEXDATE;TZID=America/Sao_Paulo:20261222T080000";
        assert_eq!(starts(daily), ["21 08:00", "23 08:00", "24 08:00"]);
        let text = format!(
            "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:a\nSUMMARY:X\n{daily}\nEND:VEVENT\n\
             BEGIN:VEVENT\nUID:a\nSUMMARY:Mudou\nRECURRENCE-ID:20261223T110000Z\nDTSTART:20261223T180000Z\nEND:VEVENT\n\
             BEGIN:VEVENT\nUID:a\nSTATUS:CANCELLED\nRECURRENCE-ID:20261224T110000Z\nDTSTART:20261224T110000Z\nEND:VEVENT\nEND:VCALENDAR"
        );
        let events = read(&text);
        assert_eq!(events.iter().map(|e| (e.title.as_str(), e.start)).collect::<Vec<_>>(), [("X", at("2026-12-21T08:00")), ("Mudou", at("2026-12-23T15:00"))]);
    }

    #[test]
    fn a_rule_that_never_happens_ends() {
        assert_eq!(starts("DTSTART:20260101T080000\nRRULE:FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=31"), [""; 0]);
    }
}
