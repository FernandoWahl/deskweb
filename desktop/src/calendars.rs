//! Ajustes › Monitoramento › Agenda: lê os calendários da pessoa por endereço `.ics`. O Windows não tem uma agenda
//! comum a todos os apps, como o Calendário do Mac; o endereço é o que Google, Outlook e iCloud têm em comum.

use crate::engine::Engine;
use crate::log::Log;
use crate::texts::t;
use deskweb_core::agenda::{AgendaEvent, CalendarSource, Problem, sorted};
use deskweb_core::http::Client;
use deskweb_core::profiles::new_id;
use deskweb_core::time::{Seconds, now};
use jiff::ZonedDateTime;
use jiff::civil::Date;
use serde_json::{Value, json};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tauri::State;

const REFRESH: Seconds = 15 * 60;
const RETRY: Seconds = 2 * 60;

struct Reading {
    source: CalendarSource,
    /// Continuam os da última leitura boa quando uma falha.
    events: Vec<AgendaEvent>,
    problem: Option<Problem>,
    /// Virou o dia: a janela de 7 dias anda.
    day: Date,
    next: Seconds,
}

pub struct Calendars {
    engine: Arc<Engine>,
    log: Arc<Log>,
    http: Client,
    readings: Mutex<Vec<Reading>>,
}

impl Calendars {
    pub fn watch(engine: Arc<Engine>, log: Arc<Log>) -> Arc<Self> {
        let calendars = Arc::new(Self { engine, log, http: Client::for_accounts(), readings: Mutex::default() });
        let watcher = Arc::clone(&calendars);
        std::thread::spawn(move || {
            loop {
                watcher.refresh();
                std::thread::sleep(Duration::from_secs(1));
            }
        });
        calendars
    }

    fn refresh(&self) {
        let sources = self.engine.wanted_calendars();
        self.readings.lock().unwrap().retain(|reading| sources.contains(&reading.source));
        let time = ZonedDateTime::now();
        for source in sources {
            let known = self.readings.lock().unwrap().iter().any(|r| r.source == source && r.day == time.date() && now() < r.next);
            if !known {
                self.read(source, &time);
            }
        }
        let events = self.readings.lock().unwrap().iter().flat_map(|r| r.events.clone()).collect();
        self.engine.set_events(sorted(events));
    }

    fn read(&self, source: CalendarSource, time: &ZonedDateTime) {
        let result = source.read(&self.http, time);
        let (events, problem) = match result {
            Ok((_, mut events)) => {
                for event in events.iter_mut().filter(|event| event.title.is_empty()) {
                    event.title = t(&self.engine.language(), "Novo evento").into();
                }
                (Some(events), None)
            }
            Err(problem) => (None, Some(problem)),
        };
        let mut readings = self.readings.lock().unwrap();
        let before = readings.iter().position(|r| r.source.id == source.id).map(|index| readings.remove(index));
        // Um servidor fora do ar não enche o registro.
        if before.as_ref().is_none_or(|b| b.problem != problem) {
            self.log.write(&match &problem {
                Some(problem) => format!("calendário indisponível: {problem:?}"),
                None => "calendário lido".into(),
            });
        }
        let events = events.or(before.map(|b| b.events)).unwrap_or_default();
        let next = now() + if problem.is_some() { RETRY } else { REFRESH };
        readings.push(Reading { source, events, problem, day: time.date(), next });
    }
}

fn describe(language: &str, problem: &Problem) -> String {
    match problem {
        Problem::Address => t(language, "Endereço inválido. Use https://…").into(),
        Problem::Fetch(_) => t(language, "Sem resposta deste endereço").into(),
        Problem::Status(status) => t(language, "O servidor respondeu %lld").replace("%lld", &status.to_string()),
        Problem::Format => t(language, "Este endereço não é de um calendário (.ics)").into(),
    }
}

type Shared<'a> = State<'a, Arc<Calendars>>;

#[tauri::command(async)]
pub fn read_calendars(calendars: Shared) -> Vec<Value> {
    let language = calendars.engine.language();
    let readings = calendars.readings.lock().unwrap();
    let row = |source: CalendarSource| {
        let reading = readings.iter().find(|r| r.source == source);
        let problem = reading.and_then(|r| r.problem.as_ref()).map(|p| describe(&language, p));
        json!({ "source": source, "events": reading.map(|r| r.events.len()), "problem": problem })
    };
    calendars.engine.with_settings(|s| s.calendars.clone()).into_iter().map(row).collect()
}

/// Sem id, é novo. Um endereço novo é lido antes: se não servir, a pessoa sabe na hora. Sem nome, vale o do arquivo.
#[tauri::command(async)]
pub fn save_calendar(calendars: Shared, mut calendar: CalendarSource) -> Result<(), String> {
    let language = calendars.engine.language();
    let fail = |problem| describe(&language, &problem);
    (calendar.name, calendar.url) = (calendar.name.trim().into(), calendar.url.trim().into());
    let host = calendar.host().ok_or_else(|| fail(Problem::Address))?;
    let before = calendars.engine.with_settings(|s| s.calendars.iter().find(|c| c.id == calendar.id).cloned());
    if calendar.name.is_empty() || before.as_ref().is_none_or(|b| b.url != calendar.url) {
        let (name, _) = calendar.read(&calendars.http, &ZonedDateTime::now()).map_err(fail)?;
        if calendar.name.is_empty() {
            calendar.name = name.unwrap_or(host);
        }
    }
    if calendar.id.is_empty() {
        calendar.id = new_id();
    }
    calendars.engine.change(|settings| settings.save_calendar(calendar))
}

#[tauri::command(async)]
pub fn remove_calendar(calendars: Shared, id: &str) -> Result<(), String> {
    calendars.engine.change(|settings| settings.calendars.retain(|c| c.id != id))
}
