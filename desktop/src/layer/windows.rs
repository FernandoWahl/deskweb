//! O Explorer desenha os ícones em `SHELLDLL_DefView`. A mensagem 0x052C, sem documentação oficial, faz o
//! `Progman` separar os ícones do papel de parede. Daí há dois arranjos:
//!
//! - **Elevado** (Windows 11 24H2 em diante): `DefView` e `WorkerW` são filhos do `Progman`. A nossa janela
//!   também vira filha dele, logo abaixo do `DefView` e acima do `WorkerW`, que tem o papel de parede.
//! - **Clássico:** a nossa janela vira filha do `WorkerW` que fica atrás dos ícones.

use super::Area;
use tauri::WebviewWindow;
use windows::core::{w, BOOL, PCWSTR};
use windows::Wdk::System::SystemServices::RtlGetVersion;
use windows::Win32::Foundation::{
    GetLastError, SetLastError, COLORREF, ERROR_ALREADY_EXISTS, HWND, LPARAM, POINT, WIN32_ERROR, WPARAM,
};
use windows::Win32::Graphics::Gdi::MapWindowPoints;
use windows::Win32::System::SystemInformation::OSVERSIONINFOW;
use windows::Win32::System::Threading::CreateMutexW;
use windows::Win32::UI::WindowsAndMessaging::*;

const SPLIT_ICONS_FROM_WALLPAPER: u32 = 0x052C;

#[derive(Clone, Copy)]
enum Layout {
    Raised { icons: HWND },
    Classic,
}

pub struct Host {
    parent: HWND,
    layout: Layout,
}

// HWND é só um identificador: o Windows aceita usá-lo em qualquer thread.
unsafe impl Send for Host {}

impl Host {
    pub fn find() -> Result<Self, String> {
        let progman = unsafe { FindWindowW(w!("Progman"), None) }
            .map_err(|_| "Progman não encontrado (o Explorer está aberto?)".to_string())?;
        unsafe {
            SendMessageTimeoutW(
                progman,
                SPLIT_ICONS_FROM_WALLPAPER,
                WPARAM(0xD),
                LPARAM(1),
                SMTO_NORMAL,
                1000,
                None,
            );
        }
        if let Some(icons) = child(Some(progman), None, w!("SHELLDLL_DefView")) {
            let ex_style = unsafe { GetWindowLongPtrW(progman, GWL_EXSTYLE) } as u32;
            if ex_style & WS_EX_NOREDIRECTIONBITMAP.0 != 0 {
                return Ok(Self { parent: progman, layout: Layout::Raised { icons } });
            }
        }
        classic_worker()
            .or_else(|| child(Some(progman), None, w!("WorkerW")))
            .map(|parent| Self { parent, layout: Layout::Classic })
            .ok_or_else(|| "nenhum WorkerW atrás dos ícones".into())
    }

    pub fn describe(&self) -> String {
        match self.layout {
            Layout::Raised { .. } => format!("arranjo elevado, dentro do Progman {:?}", self.parent.0),
            Layout::Classic => format!("arranjo clássico, dentro do WorkerW {:?}", self.parent.0),
        }
    }

    pub fn is_alive(&self) -> bool {
        exists(self.parent)
            && match self.layout {
                Layout::Raised { icons } => exists(icons),
                Layout::Classic => true,
            }
    }

    pub fn attach(&self, window: &WebviewWindow, area: Area) -> Result<(), String> {
        let hwnd = window.hwnd().map_err(|e| e.to_string())?;
        self.attach_handle(hwnd, area).map_err(|e| e.to_string())
    }

    fn attach_handle(&self, hwnd: HWND, area: Area) -> windows::core::Result<()> {
        unsafe {
            let style = GetWindowLongPtrW(hwnd, GWL_STYLE) as u32;
            let frame = WS_POPUP | WS_CAPTION | WS_THICKFRAME | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX;
            SetWindowLongPtrW(hwnd, GWL_STYLE, ((style & !frame.0) | WS_CHILD.0) as isize);

            let mut ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as u32;
            ex_style = (ex_style & !WS_EX_APPWINDOW.0) | WS_EX_TOOLWINDOW.0 | WS_EX_NOACTIVATE.0;
            if let Layout::Raised { .. } = self.layout {
                // O Progman elevado não tem superfície própria: a filha só aparece se for "layered".
                ex_style |= WS_EX_LAYERED.0;
            }
            SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style as isize);
            if let Layout::Raised { .. } = self.layout {
                SetLayeredWindowAttributes(hwnd, COLORREF(0), 255, LWA_ALPHA)?;
            }

            SetParent(hwnd, Some(self.parent))?;

            let origin = self.to_parent(area)?;
            let above = match self.layout {
                Layout::Raised { icons } => icons,
                Layout::Classic => HWND_TOP,
            };
            SetWindowPos(
                hwnd,
                Some(above),
                origin.x,
                origin.y,
                area.width,
                area.height,
                SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW,
            )?;
            if let Some(wallpaper) = self.wallpaper() {
                SetWindowPos(wallpaper, Some(HWND_BOTTOM), 0, 0, 0, 0, SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE)?;
            }
        }
        Ok(())
    }

    /// A janela continua no lugar: no pai certo, abaixo dos ícones e acima do papel de parede.
    pub fn holds(&self, window: &WebviewWindow) -> bool {
        let Ok(hwnd) = window.hwnd() else { return false };
        if !exists(hwnd) || unsafe { GetParent(hwnd) }.ok() != Some(self.parent) {
            return false;
        }
        let Layout::Raised { icons } = self.layout else { return true };
        let wallpaper = self.wallpaper();
        let mut next = unsafe { GetWindow(icons, GW_HWNDNEXT) }.ok();
        while let Some(current) = next {
            if current == hwnd {
                return true;
            }
            if Some(current) == wallpaper {
                return false;
            }
            next = unsafe { GetWindow(current, GW_HWNDNEXT) }.ok();
        }
        false
    }

    fn wallpaper(&self) -> Option<HWND> {
        match self.layout {
            Layout::Raised { .. } => child(Some(self.parent), None, w!("WorkerW")),
            Layout::Classic => None,
        }
    }

    /// Canto da área nas coordenadas do pai (com monitor à esquerda do principal, a tela começa em x negativo).
    fn to_parent(&self, area: Area) -> windows::core::Result<POINT> {
        let mut points = [POINT { x: area.x, y: area.y }];
        unsafe {
            // Zero também é resposta válida (pai em 0,0): só o código de erro diz se falhou.
            SetLastError(WIN32_ERROR(0));
            if MapWindowPoints(None, Some(self.parent), &mut points) == 0 {
                GetLastError().ok()?;
            }
        }
        Ok(points[0])
    }
}

fn exists(hwnd: HWND) -> bool {
    unsafe { IsWindow(Some(hwnd)) }.as_bool()
}

fn child(parent: Option<HWND>, after: Option<HWND>, class: PCWSTR) -> Option<HWND> {
    unsafe { FindWindowExW(parent, after, class, None) }.ok()
}

/// `WorkerW` de nível superior logo atrás da janela que tem os ícones.
fn classic_worker() -> Option<HWND> {
    unsafe extern "system" fn visit(top: HWND, found: LPARAM) -> BOOL {
        if child(Some(top), None, w!("SHELLDLL_DefView")).is_some()
            && let Some(worker) = child(None, Some(top), w!("WorkerW"))
        {
            // `found` é o Option logo abaixo, vivo durante toda a chamada de EnumWindows.
            unsafe { *(found.0 as *mut Option<HWND>) = Some(worker) };
            return false.into();
        }
        true.into()
    }
    let mut found: Option<HWND> = None;
    // Parar a busca no meio (achou) também volta como erro: vale o que foi encontrado.
    let _ = unsafe { EnumWindows(Some(visit), LPARAM(&mut found as *mut _ as isize)) };
    found
}

pub fn system_version() -> String {
    let mut info = OSVERSIONINFOW { dwOSVersionInfoSize: size_of::<OSVERSIONINFOW>() as u32, ..Default::default() };
    if unsafe { RtlGetVersion(&mut info) }.is_err() {
        return "Windows (versão desconhecida)".into();
    }
    format!("Windows {}.{}.{}", info.dwMajorVersion, info.dwMinorVersion, info.dwBuildNumber)
}

/// O mutex fica aberto até o processo terminar.
pub fn another_copy_is_running() -> bool {
    unsafe {
        let created = CreateMutexW(None, false, w!("Local\\DeskWeb.desktop"));
        created.is_ok() && GetLastError() == ERROR_ALREADY_EXISTS
    }
}
