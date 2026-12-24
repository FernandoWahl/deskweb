use super::Area;
use tauri::WebviewWindow;

pub struct Host;

impl Host {
    pub fn find() -> Result<Self, String> {
        Ok(Self)
    }

    pub fn describe(&self) -> String {
        "janela comum (fora do Windows)".into()
    }

    pub fn is_alive(&self) -> bool {
        true
    }

    pub fn attach(&self, window: &WebviewWindow, _area: Area) -> Result<(), String> {
        window.show().map_err(|e| e.to_string())
    }

    pub fn holds(&self, _window: &WebviewWindow) -> bool {
        true
    }
}

pub fn system_version() -> String {
    std::env::consts::OS.into()
}

pub fn another_copy_is_running() -> bool {
    false
}
