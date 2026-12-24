//! Eventos da agenda, no formato que a página e as regras de reunião usam (Agenda.swift).

use serde::{Deserialize, Serialize};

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
