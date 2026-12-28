//! Backup automático, com as mesmas regras do Mac (AutoBackup.swift): um por dia, em uma pasta escolhida. As contas ficam
//! de fora, porque as chaves só saem com senha. Vale para este computador: não vai no backup.

use crate::backup::EXTENSION;
use crate::profile_automation::minutes_into;
use crate::settings::read;
use crate::time::Seconds;
use jiff::{ToSpan, ZonedDateTime};
use serde::Serialize;
use serde_json::Value;
use std::path::{Path, PathBuf};

/// Depois de uma falha (disco externo desconectado, por exemplo).
pub const RETRY_AFTER: Seconds = 15 * 60;
const LAST_MINUTE: i64 = 24 * 60 - 1;
const MOST: usize = 30;

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AutoBackup {
    pub enabled: bool,
    pub folder: String,
    /// Minutos desde a meia-noite.
    pub time: i64,
    /// Quando o horário mudou depois do último: escolher uma hora que já passou só vale da próxima vez.
    time_changed: Option<Seconds>,
    /// Quantos ficam na pasta.
    pub keep: usize,
    pub last: Option<Seconds>,
    /// Os que o próprio app fez nesta pasta, do mais antigo ao mais novo: só eles podem ser apagados.
    pub files: Vec<String>,
}

impl AutoBackup {
    pub fn from_value(value: &Value) -> Self {
        Self {
            enabled: read(value, "enabled").unwrap_or(false),
            folder: read(value, "folder").unwrap_or_default(),
            time: read(value, "time").unwrap_or(12 * 60).clamp(0, LAST_MINUTE),
            time_changed: read(value, "timeChanged"),
            keep: read(value, "keep").unwrap_or(2).clamp(1, MOST),
            last: read(value, "last"),
            files: read(value, "files").unwrap_or_default(),
        }
    }

    pub fn set(&mut self, enabled: bool, time: i64, keep: usize, now: Seconds) {
        if time != self.time {
            self.time_changed = Some(now);
        }
        (self.enabled, self.time, self.keep) = (enabled, time.clamp(0, LAST_MINUTE), keep.clamp(1, MOST));
    }

    /// Pasta de um backup pedido por um agente: a que ele informar vale só para esse; sem ela, a escolhida nos Ajustes.
    pub fn agent_folder(&self, asked: Option<&str>, home: &Path) -> Result<PathBuf, String> {
        let Some(asked) = asked.map(str::trim) else {
            if self.folder.is_empty() {
                return Err("No backup folder yet. Ask the user which folder to use and call again with folder.".into());
            }
            return Ok(PathBuf::from(&self.folder));
        };
        let path = match asked.strip_prefix('~') {
            Some("") => home.to_owned(),
            Some(rest) if rest.starts_with(['/', '\\']) => home.join(&rest[1..]),
            _ => PathBuf::from(asked),
        };
        if path.is_absolute() { Ok(path) } else { Err(format!("Use the full path of the folder, not {asked}.")) }
    }

    /// Pasta nova começa do zero, e o que ficou na outra não é mais apagado.
    pub fn use_folder(&mut self, folder: String) {
        if folder != self.folder {
            *self = Self { folder, last: None, files: Vec::new(), ..self.clone() };
        }
    }

    /// Já passou do horário e o último é de antes dele. Quem estava desligado ou suspenso faz ao voltar.
    pub fn is_due(&self, now: &ZonedDateTime) -> bool {
        if !self.enabled || self.folder.is_empty() {
            return false;
        }
        let seconds = |time: &ZonedDateTime| Seconds::try_from(time.timestamp().as_second()).unwrap_or(0);
        let Some(last) = self.last.filter(|last| *last <= seconds(now)) else { return true }; // nunca fez, ou o relógio voltou
        let on = |days: i64| minutes_into(now.date().checked_sub(days.days()).ok()?, self.time, now);
        let scheduled = on(0).filter(|today| today <= now).or_else(|| on(1));
        scheduled.is_some_and(|scheduled| self.time_changed.map_or(last, |changed| changed.max(last)) < seconds(&scheduled))
    }

    /// Nome livre na pasta: outro computador pode usar a mesma. `kind` separa os automáticos dos pedidos por um agente.
    pub fn name(kind: &str, now: &ZonedDateTime, is_taken: impl Fn(&str) -> bool) -> String {
        let base = format!("DeskWeb {kind} {}", now.strftime("%Y-%m-%d %H-%M"));
        let names = (1..).map(|n| if n == 1 { format!("{base}.{EXTENSION}") } else { format!("{base} ({n}).{EXTENSION}") });
        names.into_iter().find(|name| !is_taken(name)).expect("a lista de nomes não acaba")
    }

    /// Anota o que acabou de ser feito e apaga os que passaram do limite. `remove` devolve se o arquivo não está mais lá.
    pub fn finish(&mut self, name: String, now: Seconds, remove: impl Fn(&str) -> bool) {
        self.last = Some(now);
        self.time_changed = None;
        self.files.push(name);
        let kept = self.files.split_off(self.files.len().saturating_sub(self.keep));
        self.files.retain(|name| !remove(name));
        self.files.extend(kept);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn at(day: i8, hour: i8, minute: i8) -> ZonedDateTime {
        jiff::civil::date(2026, 12, day).at(hour, minute, 0, 0).in_tz("America/Sao_Paulo").unwrap()
    }

    fn seconds(time: &ZonedDateTime) -> Seconds {
        time.timestamp().as_second().try_into().unwrap()
    }

    #[test]
    fn runs_once_a_day_and_catches_up() {
        let mut auto = AutoBackup::from_value(&json!({ "enabled": true }));
        assert_eq!((auto.keep, auto.time), (2, 720));
        assert!(!auto.is_due(&at(10, 13, 0)), "sem pasta");
        auto.use_folder("/a".into());
        assert!(auto.is_due(&at(10, 9, 0)), "o primeiro sai na hora");
        auto.finish("1".into(), seconds(&at(10, 9, 0)), |_| true);
        assert!(!auto.is_due(&at(10, 11, 59)));
        assert!(auto.is_due(&at(10, 12, 0)));
        auto.finish("2".into(), seconds(&at(10, 12, 0)), |_| true);
        assert!(!auto.is_due(&at(11, 11, 0)));
        assert!(auto.is_due(&at(14, 8, 0)), "desligado por dias: faz ao voltar");
        assert!(auto.is_due(&at(9, 8, 0)), "o relógio voltou");
        auto.set(true, 600, 2, seconds(&at(10, 13, 0)));
        assert!(!auto.is_due(&at(10, 13, 0)), "mudar o horário não faz outro na hora");
        assert!(auto.is_due(&at(11, 10, 0)));
        auto.enabled = false;
        assert!(!auto.is_due(&at(14, 13, 0)));
    }

    #[test]
    fn keeps_only_the_newest_ones_it_made() {
        let mut auto = AutoBackup::from_value(&json!({ "enabled": true, "folder": "/a" }));
        for day in 1..=5 {
            auto.finish(day.to_string(), seconds(&at(day, 12, 0)), |name| name != "2");
        }
        assert_eq!(auto.files, ["2", "4", "5"], "o que não deu para apagar é tentado de novo");
        assert_eq!(AutoBackup::from_value(&json!(auto)), auto);
        auto.use_folder("/b".into());
        assert_eq!((auto.files.len(), auto.last), (0, None), "o que ficou na outra pasta não é apagado");
        auto.set(true, 9999, 0, 0);
        assert_eq!((auto.time, auto.keep), (1439, 1));
    }

    #[test]
    fn the_name_does_not_replace_another_file() {
        let first = AutoBackup::name("auto", &at(28, 7, 5), |_| false);
        assert_eq!(first, "DeskWeb auto 2026-12-28 07-05.deskwebbackup");
        assert_eq!(AutoBackup::name("auto", &at(28, 7, 5), |name| name == first), "DeskWeb auto 2026-12-28 07-05 (2).deskwebbackup");
    }

    #[test]
    fn agent_folder() {
        let home = std::env::temp_dir(); // caminho completo em qualquer sistema
        let mut auto = AutoBackup::from_value(&json!({}));
        assert!(auto.agent_folder(None, &home).unwrap_err().contains("Ask the user"));
        assert!(auto.agent_folder(Some("copias"), &home).is_err());
        assert_eq!(auto.agent_folder(Some("~/copias"), &home), Ok(home.join("copias")));
        auto.use_folder("ajustes".into());
        assert_eq!(auto.agent_folder(None, &home), Ok("ajustes".into()));
        assert_eq!(auto.agent_folder(home.to_str(), &home), Ok(home.clone()));
        assert_eq!(auto.folder, "ajustes");
    }
}
