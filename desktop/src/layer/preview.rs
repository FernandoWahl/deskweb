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

    pub fn attach(&self, window: &WebviewWindow, _area: Area, _opacity: f64, _interactive: bool) -> Result<(), String> {
        window.show().map_err(|e| e.to_string())
    }

    pub fn holds(&self, _window: &WebviewWindow, _interactive: bool) -> bool {
        true
    }

    pub fn release_keyboard(&self, _window: &WebviewWindow) -> Result<(), String> {
        Ok(())
    }
}

pub fn system_version() -> String {
    std::env::consts::OS.into()
}

pub fn another_copy_is_running() -> bool {
    false
}

pub fn open_requested() -> bool {
    false
}

pub fn session_is_locked() -> bool {
    false
}

pub fn is_covered(_: Area) -> bool {
    false
}

pub fn restore_wallpaper() {}

pub fn monitor_identity(_: &str) -> Option<(String, String)> {
    None
}

pub fn with_menu_keyboard<T>(_: &WebviewWindow, show: impl FnOnce() -> T) -> T {
    show()
}

pub fn toggle_icons() -> Result<(), String> {
    Err("só no Windows".into())
}

pub fn cursor() -> Option<(i32, i32)> {
    None
}
