//! O que só o sistema sabe responder. O app implementa com as APIs nativas; os testes, com valores fixos.

use crate::format::SystemFormat;
use serde::{Deserialize, Serialize};

pub trait Platform: Send + Sync {
    fn format(&self) -> SystemFormat;
    /// Nada quando o sistema não informa: o grupo some do painel.
    fn power(&self) -> Option<Power>;
    fn connection(&self) -> Option<Connection>;
    fn appearance(&self) -> Appearance;
    /// Modelo do computador ("Latitude 5440").
    fn model(&self) -> Option<String>;
    /// A pessoa pediu menos animação nas configurações do sistema.
    fn reduced_motion(&self) -> bool;
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Power {
    pub has_battery: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub percent: Option<u8>,
    pub charging: bool,
    pub plugged_in: bool,
    /// Minutos até esvaziar.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub time_remaining: Option<u32>,
    pub low_power_mode: bool,
}

/// Conexão usada para sair para a internet.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Connection {
    pub online: bool,
    /// wifi, ethernet, cellular, other ou none
    #[serde(rename = "type")]
    pub kind: String,
    /// Rede tarifada.
    pub expensive: bool,
    /// Economia de dados ligada.
    pub constrained: bool,
    pub vpn: bool,
    #[serde(rename = "localIP", skip_serializing_if = "Option::is_none")]
    pub local_ip: Option<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Appearance {
    Dark,
    Light,
}
