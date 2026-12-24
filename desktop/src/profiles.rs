//! Ajustes › Perfis (ProfilesPane.swift e ProfileAutomationViews.swift). Tudo vale na hora.

use crate::engine::Engine;
use deskweb_core::profile_automation::ProfileSchedule;
use deskweb_core::profiles::{MeetingSettings, Profile};
use serde_json::Value;
use std::sync::Arc;
use tauri::State;

type Reply = Result<Value, String>;

#[tauri::command]
pub fn read_profiles(engine: State<'_, Arc<Engine>>) -> Reply {
    engine.profiles_view().map_err(|e| e.to_string())
}

#[tauri::command]
pub fn activate_profile(engine: State<'_, Arc<Engine>>, id: &str) -> Reply {
    engine.activate_profile(id)?;
    read_profiles(engine)
}

/// Copia `source`, ou começa em branco. Devolve a tela já com o novo e o id dele.
#[tauri::command]
pub fn create_profile(
    engine: State<'_, Arc<Engine>>,
    name: &str,
    symbol: &str,
    color: &str,
    source: Option<&str>,
    activate: bool,
) -> Result<(String, Value), String> {
    let mut id = String::new();
    engine.change(|settings| id = settings.create_profile(name, symbol, color, source))?;
    if activate {
        engine.activate_profile(&id)?;
    }
    Ok((id, read_profiles(engine)?))
}

#[tauri::command]
pub fn update_profile(
    engine: State<'_, Arc<Engine>>,
    id: &str,
    name: Option<&str>,
    symbol: Option<&str>,
    color: Option<&str>,
    meeting: Option<Value>,
) -> Reply {
    let edit = |profile: &mut Profile| {
        profile.restyle(name, symbol, color);
        if let Some(meeting) = &meeting {
            profile.meeting = MeetingSettings::from_value(meeting);
        }
    };
    engine.change(|settings| settings.edit_profile(id, edit))?;
    read_profiles(engine)
}

#[tauri::command]
pub fn delete_profile(engine: State<'_, Arc<Engine>>, id: &str) -> Reply {
    engine.change(|settings| settings.delete_profile(id))?;
    read_profiles(engine)
}

#[tauri::command]
pub fn save_schedule(engine: State<'_, Arc<Engine>>, schedule: Value) -> Reply {
    engine.change(|settings| settings.schedule = ProfileSchedule::from_value(&schedule))?;
    engine.follow_profiles();
    read_profiles(engine)
}
