use super::local_ip;
use deskweb_core::format::SystemFormat;
use deskweb_core::platform::{Appearance, Connection, Platform, Power};
use windows::Networking::Connectivity::{NetworkConnectivityLevel, NetworkCostType, NetworkInformation};
use windows::Win32::Foundation::ERROR_FILE_NOT_FOUND;
use windows::Win32::Globalization::{
    GetLocaleInfoEx, GetUserDefaultGeoName, GetUserPreferredUILanguages, LOCALE_STIMEFORMAT, MUI_LANGUAGE_NAME,
};
use windows::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows::Win32::System::Registry::{
    HKEY, HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, RRF_RT_REG_DWORD, REG_SZ, RRF_RT_REG_SZ, RegDeleteKeyValueW, RegGetValueW,
    RegSetKeyValueW,
};
use windows::Win32::UI::WindowsAndMessaging::{
    SPI_GETCLIENTAREAANIMATION, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS, SystemParametersInfoW,
};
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
    })
}

/// Texto até o primeiro zero; nada quando vazio.
fn text(buffer: &[u16]) -> Option<String> {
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
