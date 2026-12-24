//! Camada atrás dos ícones da área de trabalho. Só existe no Windows; nos outros sistemas é uma janela comum,
//! para conferir a página durante o desenvolvimento.

#[cfg(windows)]
mod windows;
#[cfg(windows)]
pub use self::windows::{
    Host, another_copy_is_running, cursor, is_covered, monitor_identity, open_requested, restore_wallpaper, session_is_locked, system_version,
    toggle_icons, with_menu_keyboard,
};

#[cfg(not(windows))]
mod preview;
#[cfg(not(windows))]
pub use preview::{
    Host, another_copy_is_running, cursor, is_covered, monitor_identity, open_requested, restore_wallpaper, session_is_locked, system_version,
    toggle_icons, with_menu_keyboard,
};

/// Área de um monitor em pixels físicos, nas coordenadas da área de trabalho virtual.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Area {
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
}
