use super::{activity, gpu, local_ip, wifi};
use deskweb_core::format::SystemFormat;
use deskweb_core::platform::{Activity, Appearance, Connection, Denied, Platform, Power, Space};
use std::sync::mpsc::channel;
use std::time::Duration;
use tauri::WebviewWindow;
use webview2_com::CapturePreviewCompletedHandler;
use webview2_com::Microsoft::Web::WebView2::Win32::COREWEBVIEW2_CAPTURE_PREVIEW_IMAGE_FORMAT_PNG;
use windows::Networking::Connectivity::{NetworkConnectivityLevel, NetworkCostType, NetworkInformation};
use windows::Storage::Streams::{DataReader, DataWriter, InMemoryRandomAccessStream};
use windows::System::UserProfile::LockScreen;
use windows::Win32::Foundation::ERROR_FILE_NOT_FOUND;
use windows::Win32::Globalization::{
    GetLocaleInfoEx, GetUserDefaultGeoName, GetUserPreferredUILanguages, LOCALE_STIMEFORMAT, MUI_LANGUAGE_NAME,
};
use windows::Win32::System::Com::{IStream, STREAM_SEEK_END, STREAM_SEEK_SET};
use windows::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows::Win32::System::Registry::{
    HKEY, HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, REG_SZ, RRF_RT_REG_BINARY, RRF_RT_REG_DWORD, RRF_RT_REG_SZ, RegDeleteKeyValueW, RegGetValueW,
    RegSetKeyValueW,
};
use windows::Win32::UI::Shell::SHCreateMemStream;
use windows::Win32::UI::WindowsAndMessaging::{
    SPI_GETCLIENTAREAANIMATION, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS, SystemParametersInfoW,
};
use windows::Win32::Storage::FileSystem::GetShortPathNameW;
use windows::core::{BOOL, PCWSTR, PWSTR, w};

pub struct Native;

impl Platform for Native {
    fn format(&self) -> SystemFormat {
        SystemFormat {
            languages: preferred_languages(),
            region: region(),
            // "HH:mm:ss" ou "h:mm:ss tt"
            uses_24_hour: time_format().is_none_or(|f| f.contains('H')),
        }
    }

    fn power(&self) -> Option<Power> {
        const CHARGING: u8 = 8;
        const NO_BATTERY: u8 = 128;
        const UNKNOWN: u8 = 255;
        let mut status = SYSTEM_POWER_STATUS::default();
        unsafe { GetSystemPowerStatus(&mut status) }.ok()?;
        let has_battery = status.BatteryFlag != UNKNOWN && status.BatteryFlag & NO_BATTERY == 0;
        Some(Power {
            has_battery,
            percent: (has_battery && status.BatteryLifePercent <= 100).then_some(status.BatteryLifePercent),
            charging: has_battery && status.BatteryFlag & CHARGING != 0,
            plugged_in: status.ACLineStatus == 1,
            time_remaining: (has_battery && status.BatteryLifeTime != u32::MAX).then_some(status.BatteryLifeTime / 60),
            low_power_mode: status.SystemStatusFlag == 1,
        })
    }

    fn connection(&self) -> Option<Connection> {
        // Sem conexão nenhuma, o Windows devolve um perfil nulo, que aqui chega como erro.
        Some(internet_connection().unwrap_or_else(|_| Connection {
            online: false,
            kind: "none".into(),
            expensive: false,
            constrained: false,
            vpn: false,
            local_ip: None,
            wifi: None,
        }))
    }

    fn appearance(&self) -> Appearance {
        let key = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize");
        match registry_number(HKEY_CURRENT_USER, key, w!("AppsUseLightTheme")) {
            Some(0) => Appearance::Dark,
            _ => Appearance::Light,
        }
    }

    fn model(&self) -> Option<String> {
        let key = w!("HARDWARE\\DESCRIPTION\\System\\BIOS");
        registry_text(HKEY_LOCAL_MACHINE, key, w!("SystemProductName"))
    }

    fn reduced_motion(&self) -> bool {
        // Configurações › Acessibilidade › Efeitos visuais › Efeitos de animação.
        let mut animations = BOOL(1);
        let read = unsafe {
            SystemParametersInfoW(
                SPI_GETCLIENTAREAANIMATION,
                0,
                Some((&raw mut animations).cast()),
                SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0),
            )
        };
        read.is_ok() && !animations.as_bool()
    }

    fn gpu_usage(&self) -> Option<f64> {
        gpu::usage()
    }

    fn activity(&self) -> Option<Activity> {
        Some(activity::activity())
    }

    fn wifi_name(&self) -> Result<Option<String>, Denied> {
        wifi::name()
    }

    fn desktop_icons(&self) -> bool {
        let key = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced");
        registry_number(HKEY_CURRENT_USER, key, w!("HideIcons")) != Some(1)
    }

    fn space(&self) -> Option<Space> {
        // Não há API pública para isso; o Explorer guarda aqui. Sem as chaves (nunca abriu a Visão de tarefas), nada.
        let key = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\VirtualDesktops");
        let read = |name| registry_bytes(HKEY_CURRENT_USER, key, name);
        Space::new(&read(w!("VirtualDesktopIDs"))?, &read(w!("CurrentVirtualDesktop"))?)
    }
}

fn internet_connection() -> windows::core::Result<Connection> {
    let profile = NetworkInformation::GetInternetConnectionProfile()?;
    let cost = profile.GetConnectionCost()?;
    // Tipos da IANA: 6 ethernet, 71 wi-fi, 243 e 244 celular; 23 (PPP), 53 (virtual) e 131 (túnel) são de VPN.
    let interface = profile.NetworkAdapter()?.IanaInterfaceType()?;
    Ok(Connection {
        online: profile.GetNetworkConnectivityLevel()? == NetworkConnectivityLevel::InternetAccess,
        kind: match interface {
            6 => "ethernet",
            71 => "wifi",
            243 | 244 => "cellular",
            _ => "other",
        }
        .into(),
        expensive: matches!(cost.NetworkCostType()?, NetworkCostType::Fixed | NetworkCostType::Variable),
        constrained: cost.BackgroundDataUsageRestricted().unwrap_or(false),
        vpn: matches!(interface, 23 | 53 | 131),
        local_ip: local_ip(),
        wifi: (interface == 71).then(wifi::signal).flatten(),
    })
}

/// Texto até o primeiro zero; nada quando vazio.
pub fn text(buffer: &[u16]) -> Option<String> {
    let end = buffer.iter().position(|c| *c == 0).unwrap_or(buffer.len());
    let text = String::from_utf16_lossy(&buffer[..end]).trim().to_owned();
    (!text.is_empty()).then_some(text)
}

fn preferred_languages() -> Vec<String> {
    let (mut count, mut size) = (0, 0);
    let mut buffer = Vec::new();
    unsafe {
        if GetUserPreferredUILanguages(MUI_LANGUAGE_NAME, &mut count, None, &mut size).is_err() {
            return Vec::new();
        }
        buffer.resize(size as usize, 0u16);
        let list = PWSTR(buffer.as_mut_ptr());
        if GetUserPreferredUILanguages(MUI_LANGUAGE_NAME, &mut count, Some(list), &mut size).is_err() {
            return Vec::new();
        }
    }
    // Vários textos, cada um com um zero no fim.
    buffer.split(|c| *c == 0).filter_map(text).collect()
}

fn region() -> Option<String> {
    let mut buffer = [0u16; 16];
    unsafe { GetUserDefaultGeoName(&mut buffer) };
    text(&buffer).filter(|r| r.len() == 2) // as regiões do mundo vêm como número ("001")
}

fn time_format() -> Option<String> {
    let mut buffer = [0u16; 80];
    unsafe { GetLocaleInfoEx(PCWSTR::null(), LOCALE_STIMEFORMAT, Some(&mut buffer)) };
    text(&buffer)
}

fn registry_number(root: HKEY, key: PCWSTR, name: PCWSTR) -> Option<u32> {
    let mut value = 0u32;
    let mut size = size_of::<u32>() as u32;
    let data = Some((&raw mut value).cast());
    unsafe { RegGetValueW(root, key, name, RRF_RT_REG_DWORD, None, data, Some(&mut size)) }.ok().ok()?;
    Some(value)
}

fn registry_bytes(root: HKEY, key: PCWSTR, name: PCWSTR) -> Option<Vec<u8>> {
    let mut buffer = vec![0u8; 4096];
    let mut size = buffer.len() as u32;
    let data = Some(buffer.as_mut_ptr().cast());
    unsafe { RegGetValueW(root, key, name, RRF_RT_REG_BINARY, None, data, Some(&mut size)) }.ok().ok()?;
    buffer.truncate(size as usize);
    Some(buffer)
}

fn registry_text(root: HKEY, key: PCWSTR, name: PCWSTR) -> Option<String> {
    let mut buffer = [0u16; 1024];
    let mut size = size_of_val(&buffer) as u32;
    let data = Some(buffer.as_mut_ptr().cast());
    unsafe { RegGetValueW(root, key, name, RRF_RT_REG_SZ, None, data, Some(&mut size)) }.ok().ok()?;
    text(&buffer)
}

const RUN_KEY: PCWSTR = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Run");
const RUN_NAME: PCWSTR = w!("DeskWeb");

/// Este executável, entre aspas porque o caminho pode ter espaços.
fn run_command() -> Result<String, String> {
    let path = std::env::current_exe().map_err(|e| e.to_string())?;
    Ok(format!("\"{}\"", path.display()))
}

/// Um caminho antigo (o app mudou de pasta) conta como desligado.
pub fn starts_with_system() -> bool {
    run_command().is_ok_and(|command| registry_text(HKEY_CURRENT_USER, RUN_KEY, RUN_NAME) == Some(command))
}

pub fn set_starts_with_system(on: bool) -> Result<(), String> {
    let result = if on {
        let command: Vec<u16> = run_command()?.encode_utf16().chain([0]).collect();
        let size = size_of_val(command.as_slice()) as u32;
        unsafe { RegSetKeyValueW(HKEY_CURRENT_USER, RUN_KEY, RUN_NAME, REG_SZ.0, Some(command.as_ptr().cast()), size) }
    } else {
        match unsafe { RegDeleteKeyValueW(HKEY_CURRENT_USER, RUN_KEY, RUN_NAME) } {
            ERROR_FILE_NOT_FOUND => return Ok(()), // já estava desligado
            other => other,
        }
    };
    result.ok().map_err(|e| e.to_string())
}

/// A imagem que a tela de bloqueio mostra agora; vazia quando o Windows não a informa (nunca escolhida ou Destaque).
pub fn lock_screen_image() -> Result<Vec<u8>, String> {
    let read = || {
        let stream = match LockScreen::GetImageStream() {
            Err(error) if error.code().is_ok() => return Ok(Vec::new()), // veio nula, sem erro
            other => other?,
        };
        let size = stream.Size()? as u32;
        let reader = DataReader::CreateDataReader(&stream.GetInputStreamAt(0)?)?;
        reader.LoadAsync(size)?.join()?;
        let mut image = vec![0; size as usize];
        reader.ReadBytes(&mut image)?;
        windows::core::Result::Ok(image)
    };
    read().map_err(|e| e.to_string())
}

/// Uma imagem vazia volta a que vem com o Windows.
pub fn set_lock_screen_image(image: &[u8]) -> Result<(), String> {
    let factory;
    let image = if image.is_empty() {
        let windows = std::env::var("SystemRoot").unwrap_or_else(|_| "C:\\Windows".into());
        factory = std::fs::read(format!("{windows}\\Web\\Screen\\img100.jpg")).map_err(|e| e.to_string())?;
        &factory
    } else {
        image
    };
    let write = || {
        let stream = InMemoryRandomAccessStream::new()?;
        let writer = DataWriter::CreateDataWriter(&stream.GetOutputStreamAt(0)?)?;
        writer.WriteBytes(image)?;
        writer.StoreAsync()?.join()?;
        LockScreen::SetImageStreamAsync(&stream)?.join()
    };
    write().map_err(|e: windows::core::Error| e.to_string())
}

/// Foto da página em PNG. Não chamar na thread das janelas, que é quem a tira.
pub fn capture(window: &WebviewWindow, timeout: Duration) -> Result<Vec<u8>, String> {
    let (done, wait) = channel();
    window
        .with_webview(move |webview| {
            let result = done.clone();
            let start = move || unsafe {
                let stream = SHCreateMemStream(None).ok_or_else(windows::core::Error::from_thread)?;
                let image = stream.clone();
                let finished = CapturePreviewCompletedHandler::create(Box::new(move |status| {
                    // Quem espera já pode ter desistido.
                    let _ = done.send(status.and_then(|()| read_all(&image)));
                    Ok(())
                }));
                webview.controller().CoreWebView2()?.CapturePreview(COREWEBVIEW2_CAPTURE_PREVIEW_IMAGE_FORMAT_PNG, &stream, &finished)
            };
            if let Err(error) = start() {
                let _ = result.send(Err(error));
            }
        })
        .map_err(|e| e.to_string())?;
    let image = wait.recv_timeout(timeout).map_err(|_| "a foto não saiu a tempo".to_string())?;
    image.map_err(|e| e.to_string())
}

fn read_all(stream: &IStream) -> windows::core::Result<Vec<u8>> {
    let mut size = 0;
    unsafe {
        stream.Seek(0, STREAM_SEEK_END, Some(&mut size))?;
        stream.Seek(0, STREAM_SEEK_SET, None)?;
        let mut image = vec![0u8; size as usize];
        let mut read = 0;
        stream.Read(image.as_mut_ptr().cast(), size as u32, Some(&mut read)).ok()?;
        image.truncate(read as usize);
        Ok(image)
    }
}

/// Abre a pasta no Explorador com o arquivo selecionado.
pub fn show_in_folder(path: &std::path::Path) -> Result<(), String> {
    use std::os::windows::process::CommandExt;
    // O Explorador só entende as aspas depois da vírgula, e o `arg` as poria em volta de tudo. Nome de arquivo não tem aspas.
    let select = format!("/select,\"{}\"", path.display());
    std::process::Command::new("explorer").raw_arg(select).spawn().map(|_| ()).map_err(|e| e.to_string())
}

/// Caminho curto ("C:\\Users\\JOAOSI~1"), sem espaços nem acentos. Alguns discos não têm.
pub fn short_path(path: &str) -> Option<String> {
    let mut buffer = [0u16; 1024];
    let size = unsafe { GetShortPathNameW(&windows::core::HSTRING::from(path), Some(&mut buffer)) } as usize;
    (size > 0 && size < buffer.len()).then(|| String::from_utf16_lossy(&buffer[..size]))
}
