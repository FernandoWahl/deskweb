//! Quando pausar as páginas e quanto movimento elas têm. Mesmas regras de `Energy.swift`.

use crate::platform::Power;
use serde::Serialize;
use serde_json::Value;

/// "Abaixo de 20%".
const LOW_BATTERY: u8 = 20;

/// Gravado em `page.energy`, com os mesmos campos do Mac.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct EnergySettings {
    pub pause_when_covered: bool,
    /// never, low ou always
    pub battery: String,
    pub pause_on_low_power: bool,
    /// O Windows não informa a temperatura: fica guardado para o backup servir no Mac.
    pub pause_when_hot: bool,
    /// full ou reduced
    pub motion: String,
    pub battery_motion: String,
}

impl EnergySettings {
    pub fn from_value(value: &Value) -> Self {
        let flag = |key: &str| value[key].as_bool().unwrap_or(true);
        let one_of = |key: &str, options: &[&str], default: &str| {
            value[key].as_str().filter(|v| options.contains(v)).unwrap_or(default).to_owned()
        };
        Self {
            pause_when_covered: flag("pauseWhenCovered"),
            battery: one_of("battery", &["never", "low", "always"], "low"),
            pause_on_low_power: flag("pauseOnLowPower"),
            pause_when_hot: flag("pauseWhenHot"),
            motion: one_of("motion", &["full", "reduced"], "full"),
            battery_motion: one_of("batteryMotion", &["full", "reduced"], "reduced"),
        }
    }

    pub fn reduces_motion(&self, power: Option<&Power>) -> bool {
        self.motion == "reduced" || (on_battery(power).is_some() && self.battery_motion == "reduced")
    }

    fn automatic_reason(&self, power: Option<&Power>) -> Option<PauseReason> {
        if self.pause_on_low_power && power.is_some_and(|p| p.low_power_mode) {
            return Some(PauseReason::LowPower);
        }
        let battery = on_battery(power)?;
        let low = battery.percent.is_some_and(|p| p <= LOW_BATTERY);
        (self.battery == "always" || (self.battery == "low" && low)).then_some(PauseReason::Battery)
    }
}

fn on_battery(power: Option<&Power>) -> Option<&Power> {
    power.filter(|p| p.has_battery && !p.plugged_in)
}

/// Motivo que vale para todas as telas. Mesa coberta é por tela, e tela bloqueada é tratada à parte.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PauseReason {
    Manual,
    Meeting,
    LowPower,
    Battery,
}

impl PauseReason {
    pub const ALL: [Self; 4] = [Self::Manual, Self::Meeting, Self::LowPower, Self::Battery];

    /// Em português; quem mostra traduz.
    pub fn title(self) -> &'static str {
        match self {
            Self::Manual => "Pausado por você",
            Self::Meeting => "Pausado: em reunião",
            Self::LowPower => "Pausado: economia de bateria",
            Self::Battery => "Pausado: na bateria",
        }
    }

    pub fn detail(self) -> &'static str {
        match self {
            Self::Manual => "Volta ao escolher Retomar agora",
            Self::Meeting => "Volta sozinho quando a reunião acabar",
            Self::LowPower => "Volta sozinho quando a economia de bateria desligar",
            Self::Battery => "Volta sozinho ao ligar na tomada",
        }
    }
}

/// Pausa manual ("Pausar agora") e "Retomar agora", que ignora o motivo atual até ele mudar.
#[derive(Debug, Default)]
pub struct EnergyGate {
    /// Uma reunião na agenda, com o perfil pedindo pausa.
    pub meeting: bool,
    manual: bool,
    overridden: Option<PauseReason>,
}

impl EnergyGate {
    fn automatic_reason(&self, settings: &EnergySettings, power: Option<&Power>) -> Option<PauseReason> {
        self.meeting.then_some(PauseReason::Meeting).or_else(|| settings.automatic_reason(power))
    }

    pub fn reason(&mut self, settings: &EnergySettings, power: Option<&Power>) -> Option<PauseReason> {
        if self.manual {
            return Some(PauseReason::Manual);
        }
        let automatic = self.automatic_reason(settings, power);
        if automatic.is_some() && automatic == self.overridden {
            return None;
        }
        self.overridden = None;
        automatic
    }

    pub fn pause(&mut self) {
        self.manual = true;
        self.overridden = None;
    }

    pub fn resume(&mut self, settings: &EnergySettings, power: Option<&Power>) {
        self.manual = false;
        self.overridden = self.automatic_reason(settings, power);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn battery(percent: u8, low_power_mode: bool) -> Power {
        Power {
            has_battery: true,
            percent: Some(percent),
            charging: false,
            plugged_in: false,
            time_remaining: None,
            low_power_mode,
        }
    }

    #[test]
    fn pauses_on_low_battery_and_battery_saver() {
        let settings = EnergySettings::from_value(&Value::Null);
        assert_eq!(settings.automatic_reason(Some(&battery(80, false))), None);
        assert_eq!(settings.automatic_reason(Some(&battery(20, false))), Some(PauseReason::Battery));
        assert_eq!(settings.automatic_reason(Some(&battery(80, true))), Some(PauseReason::LowPower));
        let plugged = Power { plugged_in: true, ..battery(5, false) };
        assert_eq!(settings.automatic_reason(Some(&plugged)), None);
        assert_eq!(settings.automatic_reason(None), None);
        let never = EnergySettings::from_value(&json!({ "battery": "never", "pauseOnLowPower": false }));
        assert_eq!(never.automatic_reason(Some(&battery(5, true))), None);
    }

    #[test]
    fn resuming_ignores_the_reason_until_it_changes() {
        let settings = EnergySettings::from_value(&json!({ "battery": "always" }));
        let mut gate = EnergyGate::default();
        let on_battery = battery(50, false);
        assert_eq!(gate.reason(&settings, Some(&on_battery)), Some(PauseReason::Battery));
        gate.resume(&settings, Some(&on_battery));
        assert_eq!(gate.reason(&settings, Some(&on_battery)), None);
        assert_eq!(gate.reason(&settings, Some(&battery(50, true))), Some(PauseReason::LowPower));
        gate.pause();
        assert_eq!(gate.reason(&settings, None), Some(PauseReason::Manual));
        gate.resume(&settings, None);
        assert_eq!(gate.reason(&settings, None), None);
        gate.meeting = true;
        assert_eq!(gate.reason(&settings, Some(&on_battery)), Some(PauseReason::Meeting));
        gate.meeting = false;
        assert_eq!(gate.reason(&settings, Some(&on_battery)), Some(PauseReason::Battery));
    }

    #[test]
    fn motion_is_reduced_on_battery_by_default() {
        let settings = EnergySettings::from_value(&json!({ "motion": "outro" }));
        assert!(settings.reduces_motion(Some(&battery(90, false))));
        assert!(!settings.reduces_motion(None));
        assert!(EnergySettings::from_value(&json!({ "motion": "reduced" })).reduces_motion(None));
    }
}
