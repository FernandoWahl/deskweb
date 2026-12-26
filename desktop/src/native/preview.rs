use super::local_ip;
use deskweb_core::format::SystemFormat;
use deskweb_core::platform::{Appearance, Connection, Platform, Power};

pub struct Native;

impl Platform for Native {
    fn format(&self) -> SystemFormat {
        SystemFormat { languages: vec!["pt-BR".into()], region: Some("BR".into()), uses_24_hour: true }
    }

    fn power(&self) -> Option<Power> {
        None
    }

    fn connection(&self) -> Option<Connection> {
        let local_ip = local_ip();
        Some(Connection {
            online: local_ip.is_some(),
            kind: if local_ip.is_some() { "other" } else { "none" }.into(),
            expensive: false,
            constrained: false,
            vpn: false,
            local_ip,
            wifi: None,
        })
    }

    fn appearance(&self) -> Appearance {
        Appearance::Dark
    }

    fn model(&self) -> Option<String> {
        None
    }

    fn reduced_motion(&self) -> bool {
        false
    }
}

pub fn starts_with_system() -> bool {
    false
}

pub fn set_starts_with_system(_: bool) -> Result<(), String> {
    Err("só no Windows".into())
}

pub fn lock_screen_image() -> Result<Vec<u8>, String> {
    Err("só no Windows".into())
}

pub fn set_lock_screen_image(_: &[u8]) -> Result<(), String> {
    Err("só no Windows".into())
}

pub fn capture(_: &tauri::WebviewWindow, _: std::time::Duration) -> Result<Vec<u8>, String> {
    Err("só no Windows".into())
}

pub mod media {
    use deskweb_core::now_playing::{Command, NowPlaying};

    pub struct Watcher;

    impl Watcher {
        pub fn new() -> Result<Self, &'static str> {
            Err("só no Windows")
        }

        pub fn wait(&self) {}

        pub fn read(&mut self) -> Result<Option<NowPlaying>, &'static str> {
            Ok(None)
        }
    }

    pub fn send(_: Command) -> Result<bool, &'static str> {
        Err("só no Windows")
    }
}

pub fn bring_to_front(_: &str) -> bool {
    false
}

pub fn short_path(path: &str) -> Option<String> {
    Some(path.to_owned())
}

pub fn show_in_folder(_: &std::path::Path) -> Result<(), String> {
    Err("só no Windows".into())
}

pub fn open(target: &std::ffi::OsStr) -> Result<(), String> {
    std::process::Command::new("open").arg(target).spawn().map(|_| ()).map_err(|e| e.to_string())
}

pub fn beep() {}

pub fn recycle(_: &std::path::Path) -> Result<(), String> {
    Err("só no Windows".into())
}

pub fn file_icon(_: &str) -> Option<String> {
    None
}

pub fn copy_image(_: &[u8]) -> Result<(), String> {
    Err("só no Windows".into())
}

pub mod dialog {
    use std::path::PathBuf;

    pub struct FileKind<'a> {
        pub name: &'a str,
        pub extension: &'a str,
    }

    pub fn save_file(_: isize, _: FileKind, _: &str) -> Result<Option<PathBuf>, String> {
        Err("só no Windows".into())
    }

    pub fn open_file(_: isize, _: FileKind) -> Result<Option<PathBuf>, String> {
        Err("só no Windows".into())
    }

    pub fn open_files(_: isize, _: FileKind) -> Result<Vec<PathBuf>, String> {
        Err("só no Windows".into())
    }

    pub fn open_program(_: isize, _: &str) -> Result<Option<PathBuf>, String> {
        Err("só no Windows".into())
    }

    pub fn open_folder(_: isize) -> Result<Option<PathBuf>, String> {
        Err("só no Windows".into())
    }
}

pub fn locate() -> Result<Option<deskweb_core::location::Place>, super::LocationError> {
    Err(super::LocationError::Denied)
}
