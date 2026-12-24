//! Contas de serviços (Accounts.swift): endereço e chave cadastrados uma vez e escolhidos nas opções de cada widget.
//! Ficam nos ajustes do app; a página e os widgets nunca recebem a chave.

use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Service {
    Github,
    Gitlab,
    Kanbanize,
    Ntfy,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Account {
    pub id: String,
    pub service: Service,
    pub name: String,
    pub url: String,
    pub key: String,
    /// Só no ntfy: tópicos assinados ("alertas, backup"), cada mensagem vira card em Avisos na mesa.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub topics: Option<String>,
    /// Só no ntfy: minutos que o card fica na mesa; 0 = até ser tirado; sem valor, o padrão.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub card_minutes: Option<u32>,
}
