//! `Platform` do núcleo com as APIs do sistema. Fora do Windows, valores fixos para o desenvolvimento.

#[cfg(windows)]
mod activity;
#[cfg(windows)]
pub mod dialog;
#[cfg(windows)]
mod gpu;
#[cfg(windows)]
mod location;
#[cfg(windows)]
mod shell;
#[cfg(windows)]
pub mod media;
#[cfg(windows)]
mod wifi;
#[cfg(windows)]
mod windows;
#[cfg(windows)]
pub use self::activity::bring_to_front;
#[cfg(windows)]
pub use self::location::locate;
#[cfg(windows)]
pub use self::shell::{beep, copy_image, file_icon, open, recycle, toggle_desktop_icons};
#[cfg(windows)]
pub use self::windows::{Native, capture, lock_screen_image, set_lock_screen_image, set_starts_with_system, short_path, show_in_folder, starts_with_system};

#[cfg(not(windows))]
mod preview;
#[cfg(not(windows))]
pub use preview::{dialog, media};
#[cfg(not(windows))]
pub use preview::{Native, beep, bring_to_front, capture, copy_image, file_icon, locate, open, recycle, lock_screen_image, set_lock_screen_image, set_starts_with_system, short_path, show_in_folder, starts_with_system};

use std::net::{IpAddr, Ipv4Addr, UdpSocket};

/// Por que não deu para saber onde o computador está.
#[derive(Debug)]
pub enum LocationError {
    Denied,
    Failed(String),
}

/// IP da placa que sai para a internet. "Conectar" um UDP só consulta a tabela de rotas, sem enviar nada.
fn local_ip() -> Option<String> {
    let socket = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).ok()?;
    // 192.0.2.1 é reservado para documentação (RFC 5737): não pertence a ninguém.
    socket.connect((Ipv4Addr::new(192, 0, 2, 1), 9)).ok()?;
    match socket.local_addr().ok()?.ip() {
        ip @ IpAddr::V4(v4) if !v4.is_unspecified() && !v4.is_loopback() => Some(ip.to_string()),
        _ => None,
    }
}

/// Dona das janelas de arquivo; zero é nenhuma.
pub fn window_handle(window: &tauri::WebviewWindow) -> isize {
    #[cfg(windows)]
    return window.hwnd().map_or(0, |handle| handle.0 as isize);
    #[cfg(not(windows))]
    return { let _ = window; 0 };
}
