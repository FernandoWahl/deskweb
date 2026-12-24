//! O Explorer desenha os ícones em `SHELLDLL_DefView`. A mensagem 0x052C, sem documentação oficial, faz o
//! `Progman` separar os ícones do papel de parede. Daí há dois arranjos:
//!
//! - **Elevado** (Windows 11 24H2 em diante): `DefView` e `WorkerW` são filhos do `Progman`. A nossa janela
//!   também vira filha dele, logo abaixo do `DefView` e acima do `WorkerW`, que tem o papel de parede.
//! - **Clássico:** a nossa janela vira filha do `WorkerW` que fica atrás dos ícones.
//!
//! No modo interação, nos dois, ela vira irmã do `DefView` e sobe para a frente dele: cobre os ícones e recebe mouse e
//! teclado, mas continua atrás de todas as janelas.

use super::Area;
use tauri::WebviewWindow;
use std::sync::OnceLock;
use windows::core::{w, BOOL, PCWSTR, PWSTR};
use windows::Wdk::System::SystemServices::RtlGetVersion;
use windows::Win32::Foundation::{
    GetLastError, SetLastError, COLORREF, ERROR_ALREADY_EXISTS, HANDLE, HWND, LPARAM, POINT, RECT, WAIT_OBJECT_0, WIN32_ERROR, WPARAM,
};
use windows::Win32::Devices::Display::{
    DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME, DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME, DISPLAYCONFIG_SOURCE_DEVICE_NAME,
    DISPLAYCONFIG_TARGET_DEVICE_NAME, DisplayConfigGetDeviceInfo, GetDisplayConfigBufferSizes, QDC_ONLY_ACTIVE_PATHS,
    QueryDisplayConfig,
};
use windows::Win32::Graphics::Dwm::{DWMWA_CLOAKED, DWMWA_EXTENDED_FRAME_BOUNDS, DwmGetWindowAttribute};
use windows::Win32::Graphics::Gdi::{
    GetMonitorInfoW, MONITOR_DEFAULTTONEAREST, MONITORINFO, MapWindowPoints, MonitorFromPoint,
};
use windows::Win32::System::SystemInformation::OSVERSIONINFOW;
use windows::Win32::System::RemoteDesktop::{
    WTSFreeMemory, WTSQuerySessionInformationW, WTSSessionInfoEx, WTSINFOEXW, WTS_CURRENT_SESSION, WTS_SESSIONSTATE_LOCK,
};
use windows::Win32::System::Threading::{CreateEventW, SetEvent, WaitForSingleObject};
use windows::Win32::UI::Input::KeyboardAndMouse::{GetFocus, SetFocus};
use windows::Win32::UI::WindowsAndMessaging::*;

const SPLIT_ICONS_FROM_WALLPAPER: u32 = 0x052C;

#[derive(Clone, Copy, PartialEq)]
enum Layout {
    Raised,
    Classic,
}

pub struct Host {
    parent: HWND,
    icons: HWND,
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
                return Ok(Self { parent: progman, icons, layout: Layout::Raised });
            }
        }
        if let Some((icons, worker)) = classic_worker() {
            return Ok(Self { parent: worker, icons, layout: Layout::Classic });
        }
        let icons = child(Some(progman), None, w!("SHELLDLL_DefView"));
        icons
            .zip(child(Some(progman), None, w!("WorkerW")))
            .map(|(icons, parent)| Self { parent, icons, layout: Layout::Classic })
            .ok_or_else(|| "nenhum WorkerW atrás dos ícones".into())
    }

    pub fn describe(&self) -> String {
        match self.layout {
            Layout::Raised => format!("arranjo elevado, dentro do Progman {:?}", self.parent.0),
            Layout::Classic => format!("arranjo clássico, dentro do WorkerW {:?}", self.parent.0),
        }
    }

    pub fn is_alive(&self) -> bool {
        exists(self.parent) && exists(self.icons)
    }

    /// Atrás dos ícones ou, no modo interação, na frente deles.
    pub fn attach(&self, window: &WebviewWindow, area: Area, opacity: f64, interactive: bool) -> Result<(), String> {
        let hwnd = window.hwnd().map_err(|e| e.to_string())?;
        let alpha = (opacity.clamp(0.0, 1.0) * 255.0).round() as u8;
        self.attach_handle(hwnd, area, alpha, interactive).map_err(|e| e.to_string())
    }

    fn parent(&self, interactive: bool) -> HWND {
        if interactive && let Ok(parent) = unsafe { GetParent(self.icons) } { parent } else { self.parent }
    }

    fn attach_handle(&self, hwnd: HWND, area: Area, alpha: u8, interactive: bool) -> windows::core::Result<()> {
        unsafe {
            let style = GetWindowLongPtrW(hwnd, GWL_STYLE) as u32;
            let frame = WS_POPUP | WS_CAPTION | WS_THICKFRAME | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX;
            SetWindowLongPtrW(hwnd, GWL_STYLE, ((style & !frame.0) | WS_CHILD.0) as isize);

            let mut ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as u32;
            ex_style = (ex_style & !WS_EX_APPWINDOW.0) | WS_EX_TOOLWINDOW.0 | WS_EX_NOACTIVATE.0;
            // O Progman elevado não tem superfície própria: a filha só aparece se for "layered". No clássico, só a
            // transparência precisa disso.
            let layered = self.layout == Layout::Raised || alpha < u8::MAX;
            ex_style = if layered { ex_style | WS_EX_LAYERED.0 } else { ex_style & !WS_EX_LAYERED.0 };
            SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style as isize);
            if layered {
                SetLayeredWindowAttributes(hwnd, COLORREF(0), alpha, LWA_ALPHA)?;
            }

            let parent = self.parent(interactive);
            if GetParent(hwnd).ok() != Some(parent) {
                SetParent(hwnd, Some(parent))?;
            }

            let origin = in_parent(parent, area)?;
            let above = if self.layout == Layout::Raised && !interactive { self.icons } else { HWND_TOP };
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

    /// A janela continua no lugar: no pai certo e acima do papel de parede, abaixo dos ícones ou, no modo interação,
    /// acima deles.
    pub fn holds(&self, window: &WebviewWindow, interactive: bool) -> bool {
        let Ok(hwnd) = window.hwnd() else { return false };
        if !exists(hwnd) || unsafe { GetParent(hwnd) }.ok() != Some(self.parent(interactive)) {
            return false;
        }
        if self.layout == Layout::Classic && !interactive {
            return true;
        }
        let direction = if interactive { GW_HWNDPREV } else { GW_HWNDNEXT };
        let wallpaper = self.wallpaper();
        let mut next = unsafe { GetWindow(self.icons, direction) }.ok();
        while let Some(current) = next {
            if current == hwnd {
                return true;
            }
            if Some(current) == wallpaper {
                return false;
            }
            next = unsafe { GetWindow(current, direction) }.ok();
        }
        false
    }

    fn wallpaper(&self) -> Option<HWND> {
        match self.layout {
            Layout::Raised => child(Some(self.parent), None, w!("WorkerW")),
            Layout::Classic => None,
        }
    }

    /// Devolve o teclado aos ícones se ele estava na página: atrás deles, ela continuaria recebendo o que se digita.
    /// O trabalho fica para a thread das janelas, a única que pode mudar o foco delas.
    pub fn release_keyboard(&self, window: &WebviewWindow) -> Result<(), String> {
        let icons = self.icons.0 as usize;
        let page = window.hwnd().map_err(|e| e.to_string())?.0 as usize;
        let release = move || unsafe {
            let focus = GetFocus();
            if !focus.is_invalid() && IsChild(HWND(page as _), focus).as_bool() {
                // Falhar aqui só deixa o teclado onde estava, até o próximo clique.
                let _ = SetFocus(Some(HWND(icons as _)));
            }
        };
        window.run_on_main_thread(release).map_err(|e| e.to_string())
    }
}

/// Mostra um menu com o teclado fora da página, senão Esc e as setas iriam para ela. Só na thread das janelas.
pub fn with_menu_keyboard<T>(window: &WebviewWindow, show: impl FnOnce() -> T) -> T {
    let page = window.hwnd().ok();
    unsafe {
        // As janelas do WebView2 passam o foco adiante, até a página: quem segura o teclado é uma vazia, só do menu.
        let style = WS_CHILD | WS_VISIBLE;
        let holder = CreateWindowExW(WS_EX_NOPARENTNOTIFY, w!("STATIC"), None, style, 0, 0, 0, 0, page, None, None, None).ok();
        if holder.is_some() {
            let _ = SetFocus(holder);
        }
        let shown = show();
        let _ = SetFocus(page);
        if let Some(holder) = holder {
            let _ = DestroyWindow(holder);
        }
        shown
    }
}

/// Canto da área nas coordenadas do pai (com monitor à esquerda do principal, a tela começa em x negativo).
fn in_parent(parent: HWND, area: Area) -> windows::core::Result<POINT> {
    let mut points = [POINT { x: area.x, y: area.y }];
    unsafe {
        // Zero também é resposta válida (pai em 0,0): só o código de erro diz se falhou.
        SetLastError(WIN32_ERROR(0));
        if MapWindowPoints(None, Some(parent), &mut points) == 0 {
            GetLastError().ok()?;
        }
    }
    Ok(points[0])
}

fn exists(hwnd: HWND) -> bool {
    unsafe { IsWindow(Some(hwnd)) }.as_bool()
}

fn child(parent: Option<HWND>, after: Option<HWND>, class: PCWSTR) -> Option<HWND> {
    unsafe { FindWindowExW(parent, after, class, None) }.ok()
}

/// Os ícones e o `WorkerW` de nível superior logo atrás da janela que os tem.
fn classic_worker() -> Option<(HWND, HWND)> {
    unsafe extern "system" fn visit(top: HWND, found: LPARAM) -> BOOL {
        if let Some(icons) = child(Some(top), None, w!("SHELLDLL_DefView"))
            && let Some(worker) = child(None, Some(top), w!("WorkerW"))
        {
            // `found` é o Option logo abaixo, vivo durante toda a chamada de EnumWindows.
            unsafe { *(found.0 as *mut Option<(HWND, HWND)>) = Some((icons, worker)) };
            return false.into();
        }
        true.into()
    }
    let mut found: Option<(HWND, HWND)> = None;
    // Parar a busca no meio (achou) também volta como erro: vale o que foi encontrado.
    let _ = unsafe { EnumWindows(Some(visit), LPARAM(&mut found as *mut _ as isize)) };
    found
}

/// Sem a nossa janela, o Windows pode deixar a área de trabalho preta: reaplicar a imagem atual a redesenha. Nada é
/// gravado, a escolha da pessoa não muda. O instalador faz o mesmo (installer.nsi).
pub fn restore_wallpaper() {
    let mut path = [0u16; 1024];
    let data = Some(path.as_mut_ptr().cast());
    let nothing_saved = SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0);
    // Se falhar, resta o que já estava na tela.
    unsafe {
        if SystemParametersInfoW(SPI_GETDESKWALLPAPER, path.len() as u32, data, nothing_saved).is_ok() {
            let _ = SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, data, nothing_saved);
        }
    }
}

/// Mostra ou esconde os ícones da área de trabalho.
pub fn toggle_icons() -> Result<(), String> {
    let host = Host::find()?;
    crate::native::toggle_desktop_icons(host.icons);
    Ok(())
}

/// Onde o mouse está, em pixels físicos.
pub fn cursor() -> Option<(i32, i32)> {
    let mut point = POINT::default();
    unsafe { GetCursorPos(&mut point) }.ok()?;
    Some((point.x, point.y))
}

pub fn system_version() -> String {
    let mut info = OSVERSIONINFOW { dwOSVersionInfoSize: size_of::<OSVERSIONINFOW>() as u32, ..Default::default() };
    if unsafe { RtlGetVersion(&mut info) }.is_err() {
        return "Windows (versão desconhecida)".into();
    }
    format!("Windows {}.{}.{}", info.dwMajorVersion, info.dwMinorVersion, info.dwBuildNumber)
}

/// O evento fica aberto até o processo terminar.
pub fn another_copy_is_running() -> bool {
    unsafe {
        // Um evento serve de trava e de recado: abrir o app de novo pede à cópia aberta que mostre os ajustes.
        let Ok(event) = CreateEventW(None, false, false, w!("Local\\DeskWeb.desktop")) else { return false };
        if GetLastError() == ERROR_ALREADY_EXISTS {
            // Quem está na frente é esta cópia, recém-aberta: deixa a outra trazer a janela dela.
            let _ = AllowSetForegroundWindow(ASFW_ANY);
            let _ = SetEvent(event);
            return true;
        }
        let _ = OPEN_REQUEST.set(event.0 as usize);
        false
    }
}

static OPEN_REQUEST: OnceLock<usize> = OnceLock::new();

/// Alguém abriu o app outra vez desde a última pergunta?
pub fn open_requested() -> bool {
    OPEN_REQUEST.get().is_some_and(|event| unsafe { WaitForSingleObject(HANDLE(*event as _), 0) } == WAIT_OBJECT_0)
}

pub fn session_is_locked() -> bool {
    let mut data = PWSTR::null();
    let mut size = 0;
    unsafe {
        if WTSQuerySessionInformationW(None, WTS_CURRENT_SESSION, WTSSessionInfoEx, &mut data, &mut size).is_err() {
            return false;
        }
        let info = &*(data.0 as *const WTSINFOEXW);
        let locked = info.Level == 1 && info.Data.WTSInfoExLevel1.SessionFlags as u32 == WTS_SESSIONSTATE_LOCK;
        WTSFreeMemory(data.0.cast());
        locked
    }
}

/// Alguma janela cobre toda a área útil do monitor (tela cheia ou maximizada)?
pub fn is_covered(screen: Area) -> bool {
    unsafe extern "system" fn check(hwnd: HWND, work: LPARAM) -> BOOL {
        // `work` é o RECT logo abaixo, vivo durante toda a chamada de EnumWindows.
        (!unsafe { covers(hwnd, &*(work.0 as *const RECT)) }).into()
    }
    let center = POINT { x: screen.x + screen.width / 2, y: screen.y + screen.height / 2 };
    let mut info = MONITORINFO { cbSize: size_of::<MONITORINFO>() as u32, ..Default::default() };
    unsafe {
        if !GetMonitorInfoW(MonitorFromPoint(center, MONITOR_DEFAULTTONEAREST), &mut info).as_bool() {
            return false;
        }
        // Parar no meio (achou uma) chega aqui como erro.
        EnumWindows(Some(check), LPARAM(&raw const info.rcWork as isize)).is_err()
    }
}

unsafe fn covers(hwnd: HWND, work: &RECT) -> bool {
    unsafe {
        if !IsWindowVisible(hwnd).as_bool() || IsIconic(hwnd).as_bool() {
            return false;
        }
        // Barras, sobreposições que deixam o clique passar e a própria área de trabalho não contam.
        let ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as u32;
        if ex_style & (WS_EX_TOOLWINDOW.0 | WS_EX_TRANSPARENT.0 | WS_EX_NOACTIVATE.0) != 0 {
            return false;
        }
        let mut class = [0u16; 32];
        let length = GetClassNameW(hwnd, &mut class) as usize;
        if ["Progman", "WorkerW"].contains(&String::from_utf16_lossy(&class[..length]).as_str()) {
            return false;
        }
        // Janelas de outras áreas de trabalho e apps suspensos continuam "visíveis", mas escondidos pelo DWM.
        let mut cloaked = 0u32;
        let read = DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, (&raw mut cloaked).cast(), size_of::<u32>() as u32);
        if read.is_ok() && cloaked != 0 {
            return false;
        }
        let mut bounds = RECT::default();
        let size = size_of::<RECT>() as u32;
        DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, (&raw mut bounds).cast(), size).is_ok()
            && bounds.left <= work.left
            && bounds.top <= work.top
            && bounds.right >= work.right
            && bounds.bottom >= work.bottom
    }
}

/// Id que continua o mesmo ao religar o monitor na mesma porta, e o nome do modelo ("DELL P2419H", vazio se o monitor
/// não informa). O nome do Windows (`\\\\.\\DISPLAY1`) muda conforme a ordem em que as telas são ligadas.
pub fn monitor_identity(gdi_name: &str) -> Option<(String, String)> {
    unsafe {
        let (mut path_count, mut mode_count) = (0, 0);
        GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &mut path_count, &mut mode_count).ok().ok()?;
        let mut paths = vec![Default::default(); path_count as usize];
        let mut modes = vec![Default::default(); mode_count as usize];
        QueryDisplayConfig(
            QDC_ONLY_ACTIVE_PATHS,
            &mut path_count,
            paths.as_mut_ptr(),
            &mut mode_count,
            modes.as_mut_ptr(),
            None,
        )
        .ok()
        .ok()?;
        for path in &paths[..path_count as usize] {
            let mut source = DISPLAYCONFIG_SOURCE_DEVICE_NAME::default();
            source.header.r#type = DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME;
            source.header.size = size_of_val(&source) as u32;
            source.header.adapterId = path.sourceInfo.adapterId;
            source.header.id = path.sourceInfo.id;
            if DisplayConfigGetDeviceInfo(&mut source.header) != 0 || text(&source.viewGdiDeviceName) != gdi_name {
                continue;
            }
            let mut target = DISPLAYCONFIG_TARGET_DEVICE_NAME::default();
            target.header.r#type = DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME;
            target.header.size = size_of_val(&target) as u32;
            target.header.adapterId = path.targetInfo.adapterId;
            target.header.id = path.targetInfo.id;
            if DisplayConfigGetDeviceInfo(&mut target.header) != 0 {
                return None;
            }
            // "\\\\?\\DISPLAY#DEL40F1#5&2a3b&0&UID4352#{guid}": bastam o modelo e a conexão.
            let device = text(&target.monitorDevicePath);
            let id = device.split('#').skip(1).take(2).collect::<Vec<_>>().join("#");
            return (!id.is_empty()).then(|| (id, text(&target.monitorFriendlyDeviceName)));
        }
        None
    }
}

fn text(buffer: &[u16]) -> String {
    let end = buffer.iter().position(|&c| c == 0).unwrap_or(buffer.len());
    String::from_utf16_lossy(&buffer[..end]).trim().to_owned()
}
