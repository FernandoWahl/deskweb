//! App em primeiro plano, tempo sem uso e volume.

use super::windows::text;
use deskweb_core::platform::Activity;
use std::sync::{Mutex, OnceLock};
use windows::Win32::Foundation::{CloseHandle, HWND, LPARAM};
use windows::Win32::Media::Audio::Endpoints::IAudioEndpointVolume;
use windows::Win32::Media::Audio::{IMMDeviceEnumerator, MMDeviceEnumerator, eMultimedia, eRender};
use windows::Win32::Storage::FileSystem::{GetFileVersionInfoSizeW, GetFileVersionInfoW, VerQueryValueW};
use windows::Win32::System::Com::{CLSCTX_ALL, CoCreateInstance, CoIncrementMTAUsage};
use windows::Win32::System::SystemInformation::GetTickCount;
use windows::Win32::System::Threading::{
    OpenProcess, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION, QueryFullProcessImageNameW,
};
use windows::Win32::UI::Input::KeyboardAndMouse::{GetLastInputInfo, LASTINPUTINFO};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, FindWindowExW, GetForegroundWindow, GetWindowTextLengthW, GetWindowThreadProcessId, IsIconic, IsWindowVisible,
    SW_RESTORE, SetForegroundWindow, ShowWindow,
};
use windows::core::{BOOL, HSTRING, PWSTR, w};

pub fn activity() -> Activity {
    let app = front_app();
    let sound = sound().ok();
    Activity {
        front_app: app.as_ref().map(|(name, _)| name.clone()),
        front_app_id: app.map(|(_, id)| id),
        idle: idle(),
        volume: sound.map(|(volume, _)| volume),
        muted: sound.map(|(_, muted)| muted),
    }
}

fn idle() -> u64 {
    let mut last = LASTINPUTINFO { cbSize: size_of::<LASTINPUTINFO>() as u32, dwTime: 0 };
    let read = unsafe { GetLastInputInfo(&mut last) }.as_bool();
    // Os dois contadores dão a volta juntos a cada 49 dias.
    if read { u64::from(unsafe { GetTickCount() }.wrapping_sub(last.dwTime)) / 1000 } else { 0 }
}

/// Nome do app e do executável.
fn front_app() -> Option<(String, String)> {
    /// Caminho e nome do último: ler a versão do arquivo a cada leitura seria à toa.
    static LAST: Mutex<Option<(String, String)>> = Mutex::new(None);
    let mut path = process_path(unsafe { GetForegroundWindow() })?;
    if path.ends_with("\\ApplicationFrameHost.exe") {
        // Moldura dos apps da Loja: o app é a janela de dentro.
        let inside = unsafe { FindWindowExW(Some(GetForegroundWindow()), None, w!("Windows.UI.Core.CoreWindow"), None) };
        path = inside.ok().and_then(process_path).unwrap_or(path);
    }
    let id = path.rsplit('\\').next()?.to_owned();
    let mut last = LAST.lock().unwrap();
    if let Some((_, name)) = last.as_ref().filter(|(known, _)| *known == path) {
        return Some((name.clone(), id));
    }
    let name = description(&path).unwrap_or_else(|| id.trim_end_matches(".exe").to_owned());
    *last = Some((path, name.clone()));
    Some((name, id))
}

/// Traz para a frente uma janela do programa ("WindowsTerminal.exe"). Devolve se achou.
pub fn bring_to_front(program: &str) -> bool {
    struct Search<'a> {
        program: &'a str,
        found: Option<HWND>,
    }
    unsafe extern "system" fn check(window: HWND, search: LPARAM) -> BOOL {
        let search = unsafe { &mut *(search.0 as *mut Search) };
        let has_title = unsafe { IsWindowVisible(window).as_bool() && GetWindowTextLengthW(window) > 0 };
        let is_it = || process_path(window).is_some_and(|p| p.rsplit('\\').next().is_some_and(|n| n.eq_ignore_ascii_case(search.program)));
        if has_title && is_it() {
            search.found = Some(window);
        }
        search.found.is_none().into()
    }
    let mut search = Search { program, found: None };
    unsafe {
        // Também dá "erro" quando a busca para antes do fim.
        let _ = EnumWindows(Some(check), LPARAM(&raw mut search as isize));
        let Some(window) = search.found else { return false };
        if IsIconic(window).as_bool() {
            let _ = ShowWindow(window, SW_RESTORE);
        }
        SetForegroundWindow(window).as_bool()
    }
}

fn process_path(window: HWND) -> Option<String> {
    let mut process = 0;
    let mut buffer = [0u16; 1024];
    let mut size = buffer.len() as u32;
    unsafe {
        GetWindowThreadProcessId(window, Some(&mut process));
        if process == 0 {
            return None;
        }
        let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, process).ok()?;
        let read = QueryFullProcessImageNameW(handle, PROCESS_NAME_WIN32, PWSTR(buffer.as_mut_ptr()), &mut size);
        let _ = CloseHandle(handle);
        read.ok()?;
    }
    text(&buffer)
}

/// "Descrição do arquivo" do executável: "Google Chrome", "Visual Studio Code".
fn description(path: &str) -> Option<String> {
    let path = HSTRING::from(path);
    unsafe {
        let size = GetFileVersionInfoSizeW(&path, None);
        let mut data = vec![0u8; size as usize];
        GetFileVersionInfoW(&path, None, size, data.as_mut_ptr().cast()).ok()?;
        let query = |name: &str| {
            let (mut value, mut length) = (std::ptr::null_mut(), 0);
            VerQueryValueW(data.as_ptr().cast(), &HSTRING::from(name), &mut value, &mut length).as_bool().then_some(())?;
            (length > 0).then(|| std::slice::from_raw_parts(value.cast::<u16>(), length as usize))
        };
        // Idioma e página de código, em dois números.
        let language = query("\\VarFileInfo\\Translation").map_or([0x409, 0x4B0], |pair| {
            // O tamanho deste vem em bytes: quatro por idioma.
            [pair[0], pair[1]]
        });
        text(query(&format!("\\StringFileInfo\\{:04x}{:04x}\\FileDescription", language[0], language[1]))?)
    }
}

/// Volume (0 a 100) e mudo da saída de som em uso. Erro sem saída de som.
fn sound() -> windows::core::Result<(u8, bool)> {
    /// Deixa qualquer thread usar COM sem preparar cada uma.
    static COM: OnceLock<bool> = OnceLock::new();
    unsafe {
        COM.get_or_init(|| CoIncrementMTAUsage().is_ok());
        let devices: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
        let volume: IAudioEndpointVolume = devices.GetDefaultAudioEndpoint(eRender, eMultimedia)?.Activate(CLSCTX_ALL, None)?;
        let level = (volume.GetMasterVolumeLevelScalar()? * 100.0).round() as u8;
        Ok((level, volume.GetMute()?.as_bool()))
    }
}
