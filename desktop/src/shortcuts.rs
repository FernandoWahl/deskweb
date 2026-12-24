//! Atalhos globais, os mesmos do Mac (Shortcuts.swift) com a tecla Windows no lugar de ⌘. Ctrl+Alt sozinho não serve: é o
//! AltGr, que digita acentos em vários teclados.

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Shortcut {
    Interactive,
    Settings,
}

impl Shortcut {
    pub const ALL: [Self; 2] = [Self::Interactive, Self::Settings];

    fn key(self) -> char {
        match self {
            Self::Interactive => 'I',
            Self::Settings => 'A',
        }
    }

    pub fn display(self) -> String {
        format!("Ctrl+Alt+Win+{}", self.key())
    }
}

/// Escuta numa thread própria até o app fechar. `failed` recebe os que outro app já usa.
#[cfg(windows)]
pub fn listen(pressed: impl Fn(Shortcut) + Send + 'static, failed: impl Fn(Shortcut) + Send + 'static) {
    use windows::Win32::UI::Input::KeyboardAndMouse::{MOD_ALT, MOD_CONTROL, MOD_NOREPEAT, MOD_WIN, RegisterHotKey};
    use windows::Win32::UI::WindowsAndMessaging::{GetMessageW, MSG, WM_HOTKEY};

    std::thread::spawn(move || {
        for (id, shortcut) in Shortcut::ALL.into_iter().enumerate() {
            let modifiers = MOD_CONTROL | MOD_ALT | MOD_WIN | MOD_NOREPEAT;
            if unsafe { RegisterHotKey(None, id as i32, modifiers, shortcut.key() as u32) }.is_err() {
                failed(shortcut);
            }
        }
        let mut message = MSG::default();
        // 0 é o fim da fila e -1 é erro: nos dois casos não há mais o que escutar.
        while unsafe { GetMessageW(&mut message, None, 0, 0) }.0 > 0 {
            if message.message == WM_HOTKEY
                && let Some(shortcut) = Shortcut::ALL.get(message.wParam.0)
            {
                pressed(*shortcut);
            }
        }
    });
}

#[cfg(not(windows))]
pub fn listen(_: impl Fn(Shortcut) + Send + 'static, _: impl Fn(Shortcut) + Send + 'static) {}
