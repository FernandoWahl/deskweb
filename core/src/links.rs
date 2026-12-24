//! O que um widget pode abrir fora do DeskWeb. Os da galeria nasceram no Mac: os apps e as telas de ajustes dele viram os
//! equivalentes do Windows.

/// O equivalente, por um pedaço do endereço ou do id do Mac.
const EQUIVALENTS: [(&str, &str); 18] = [
    ("com.apple.activitymonitor", "taskmgr.exe"),
    ("com.apple.clock", "ms-clock:"),
    ("com.apple.diskutility", "diskmgmt.msc"),
    ("com.apple.ical", "outlookcal:"),
    ("com.apple.mail", "mailto:"),
    ("com.apple.reminders", "ms-to-do:"),
    ("com.apple.systemprofiler", "ms-settings:about"),
    ("com.apple.weather", "bingweather:"),
    ("com.apple.calculator", "calculator:"),
    ("com.apple.notes", "onenote:"),
    ("com.apple.finder", "explorer.exe"),
    ("com.apple.terminal", "wt.exe"),
    ("com.apple.battery-settings", "ms-settings:powersleep"),
    ("com.apple.network-settings", "ms-settings:network-status"),
    ("com.apple.sound-settings", "ms-settings:sound"),
    ("com.apple.wifi-settings", "ms-settings:network-wifi"),
    ("com.apple.displays-settings", "ms-settings:display"),
    ("com.apple.systempreferences", "ms-settings:"),
];

fn equivalent(text: &str) -> Option<&'static str> {
    let text = text.to_lowercase();
    EQUIVALENTS.iter().find(|(mac, _)| text.contains(mac)).map(|(_, windows)| *windows)
}

/// `deskweb.open(url)`: web, e-mail, telefone e Configurações.
pub fn url(text: &str) -> Option<&str> {
    let text = text.trim();
    let scheme = text.split_once(':')?.0.to_lowercase();
    match scheme.as_str() {
        _ if text.len() > 4096 => None,
        "http" | "https" | "mailto" | "tel" | "ms-settings" => Some(text),
        "x-apple.systempreferences" => Some(equivalent(text).unwrap_or("ms-settings:")),
        "ical" => equivalent("com.apple.ical"),
        "x-apple-reminderkit" => equivalent("com.apple.reminders"),
        _ => None,
    }
}

/// `deskweb.openApp(id)`: um app do Mac vira o do Windows.
pub fn app(id: &str) -> Option<&'static str> {
    id.starts_with("com.apple.").then(|| equivalent(id)).flatten()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::root;

    #[test]
    fn only_known_schemes_leave_the_desk() {
        assert_eq!(url(" https://a.com/?q=x "), Some("https://a.com/?q=x"));
        assert_eq!(url("x-apple.systempreferences:com.apple.Sound-Settings.extension"), Some("ms-settings:sound"));
        assert_eq!(url("x-apple.systempreferences:outra"), Some("ms-settings:"));
        for bad in ["file:///C:/a.exe", "javascript:alert(1)", "sem esquema", "calc.exe"] {
            assert_eq!(url(bad), None, "{bad}");
        }
        assert_eq!((app("com.apple.ActivityMonitor"), app("calc.exe"), app("com.apple.Outro")), (Some("taskmgr.exe"), None, None));
    }

    /// Todo widget da galeria que serve no Windows abre algo aqui.
    #[test]
    fn every_gallery_widget_opens_something() {
        for entry in std::fs::read_dir(root().join("gallery")).unwrap() {
            let path = entry.unwrap().path();
            let Ok(source) = std::fs::read_to_string(&path) else { continue };
            if !path.to_string_lossy().ends_with(".widget.vue") || source.contains("\"platform\": \"mac\"") {
                continue;
            }
            for id in source.split('"').filter_map(|text| text.strip_prefix("app:")) {
                assert!(app(id).is_some(), "{id} em {}", path.display());
            }
        }
    }
}
