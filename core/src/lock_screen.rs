//! Ajustes › Tela de bloqueio: uma foto parada do papel de parede vira a imagem da tela de bloqueio (LockScreen.swift).

use crate::platform::Power;
use crate::time::Seconds;
use serde::Serialize;
use serde_json::Value;

/// Abaixo disto, na bateria, a foto espera.
const LOW_BATTERY: u8 = 20;

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LockScreenSettings {
    pub enabled: bool,
    /// Minutos entre as fotos.
    pub interval: u64,
    /// Refaz a foto quando o computador bloqueia.
    pub refresh_on_lock: bool,
}

impl LockScreenSettings {
    const INTERVALS: [u64; 4] = [2, 5, 10, 15];

    pub fn from_value(value: &Value) -> Self {
        Self {
            enabled: value["enabled"].as_bool().unwrap_or(false),
            interval: value["interval"].as_u64().filter(|i| Self::INTERVALS.contains(i)).unwrap_or(5),
            refresh_on_lock: value["refreshOnLock"].as_bool().unwrap_or(true),
        }
    }

    /// Passou o intervalo desde a última foto? Fora da economia de energia. Quem chama só pergunta com a tela em uso.
    pub fn is_due(&self, last: Seconds, now: Seconds, power: Option<&Power>) -> bool {
        let saving = power.is_some_and(|p| {
            p.low_power_mode || (p.has_battery && !p.plugged_in && p.percent.is_some_and(|percent| percent < LOW_BATTERY))
        });
        self.enabled && !saving && (last > now || now - last >= self.interval * 60)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn invalid_values_use_the_defaults() {
        let settings = LockScreenSettings::from_value(&json!({ "enabled": "sim", "interval": 3 }));
        assert_eq!(settings, LockScreenSettings { enabled: false, interval: 5, refresh_on_lock: true });
        let saved = json!({ "enabled": true, "interval": 15, "refreshOnLock": false });
        assert_eq!(serde_json::to_value(LockScreenSettings::from_value(&saved)).unwrap(), saved);
    }

    #[test]
    fn waits_for_the_interval_and_saves_battery() {
        let settings = LockScreenSettings { enabled: true, interval: 2, refresh_on_lock: true };
        assert!(!settings.is_due(1000, 1119, None));
        assert!(settings.is_due(1000, 1120, None));
        let battery = |percent, low_power_mode, plugged_in| Power {
            has_battery: true,
            percent: Some(percent),
            charging: false,
            plugged_in,
            time_remaining: None,
            low_power_mode,
        };
        assert!(settings.is_due(1000, 1120, Some(&battery(50, false, false))));
        assert!(!settings.is_due(1000, 1120, Some(&battery(10, false, false))));
        assert!(settings.is_due(1000, 1120, Some(&battery(10, false, true))));
        assert!(!settings.is_due(1000, 1120, Some(&battery(90, true, true))));
        assert!(!LockScreenSettings { enabled: false, ..settings }.is_due(0, 5000, None));
    }
}
