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
    /// % de uso da placa de vídeo.
    fn gpu_usage(&self) -> Option<f64> {
        None
    }
    fn activity(&self) -> Option<Activity> {
        None
    }
    /// Nome da rede Wi-Fi conectada. No Windows, só com a permissão de Localização.
    fn wifi_name(&self) -> Result<Option<String>, Denied> {
        Ok(None)
    }
    /// Área de trabalho virtual em uso, a mesma em todas as telas.
    fn space(&self) -> Option<Space> {
        None
    }
    /// Os ícones da área de trabalho estão à mostra.
    fn desktop_icons(&self) -> bool {
        true
    }
}

/// Falta permissão do sistema.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Denied;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Activity {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub front_app: Option<String>,
    /// O executável, como "Code.exe".
    #[serde(skip_serializing_if = "Option::is_none")]
    pub front_app_id: Option<String>,
    /// Segundos sem teclado e mouse.
    pub idle: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volume: Option<u8>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub muted: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Space {
    /// 1 = a primeira
    pub index: usize,
    pub id: u32,
    pub count: usize,
    pub fullscreen: bool,
}

impl Space {
    /// `all`: os identificadores de todas, 16 bytes cada, na ordem da Visão de tarefas.
    pub fn new(all: &[u8], current: &[u8]) -> Option<Self> {
        let position = all.as_chunks::<16>().0.iter().position(|id| id == current)?;
        let id = u32::from_le_bytes(current[..4].try_into().ok()?);
        Some(Self { index: position + 1, id, count: all.len() / 16, fullscreen: false })
    }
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
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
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
    #[serde(skip_serializing_if = "Option::is_none")]
    pub wifi: Option<Wifi>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Wifi {
    /// Sinal, em dBm.
    pub rssi: i32,
    /// Mbps
    pub tx_rate: f64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Appearance {
    Dark,
    Light,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_the_current_desktop() {
        let ids: Vec<u8> = [[1u8; 16], [2; 16], [3; 16]].concat();
        let space = Space::new(&ids, &[2; 16]).unwrap();
        assert_eq!((space.index, space.count, space.id), (2, 3, 0x0202_0202));
        assert_eq!(Space::new(&ids, &[9; 16]), None);
        assert_eq!(Space::new(&[], &[]), None);
    }
}
