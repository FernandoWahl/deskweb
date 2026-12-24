//! Os parâmetros `deskweb_*` no endereço das páginas por URL (docs/API.md). Mesmos nomes e formatos de `queryItems` no
//! Mac (DeskContext, PageSettings, Formats e SystemMetrics); contract/fixtures/url-windows.json traz um exemplo.

use serde_json::{Map, Value};

/// Ajustes da página, na ordem do Mac: campo e nome no endereço.
const SETTINGS: [(&str, &str); 26] = [
    ("opacity", "opacity"),
    ("widgetOpacity", "widget_opacity"),
    ("clock", "clock"),
    ("seconds", "seconds"),
    ("date", "date"),
    ("context", "context"),
    ("template", "template"),
    ("city", "city"),
    ("latitude", "lat"),
    ("longitude", "lon"),
    ("info", "info"),
    ("infoBottom", "info_bottom"),
    ("skyContext", "sky_context"),
    ("skyClock", "sky_clock"),
    ("skyDate", "sky_date"),
    ("skyPlace", "sky_place"),
    ("landscape", "landscape"),
    ("sunPath", "sun_path"),
    ("weather", "weather"),
    ("weatherEffects", "weather_effects"),
    ("weatherInfo", "weather_info"),
    ("panelGroups", "panel_groups"),
    ("panelLayout", "panel_layout"),
    ("panelClock", "panel_clock"),
    ("panelCharts", "panel_charts"),
    ("panelAlerts", "panel_alerts"),
];

/// `context` e `system` são os mesmos valores que a página recebe em `window.deskweb`.
pub fn parameters(context: &Value, system: &Value) -> Vec<(String, String)> {
    let mut items = Vec::new();
    let mut add = |name: &str, value: String| items.push((format!("deskweb_{name}"), value));

    let screen = &context["screen"];
    add("screen", text(&screen["id"]));
    add("screen_name", text(&screen["name"]));
    add("screen_index", text(&screen["index"]));
    if let Some(space) = context["space"].as_object() {
        add("space", text(&space["index"]));
        add("space_id", text(&space["id"]));
        add("space_count", text(&space["count"]));
    }
    add("reduced_motion", text(&context["reducedMotion"]));

    for (field, name) in SETTINGS {
        let value = &context["settings"][field];
        let decimals = match field {
            "opacity" | "widgetOpacity" => Some(2),
            "latitude" | "longitude" => Some(4),
            _ => None,
        };
        add(name, match (decimals, value.as_f64()) {
            (Some(decimals), Some(number)) => format!("{number:.decimals$}"),
            _ => text(value),
        });
    }

    let format = &context["format"];
    add("locale", text(&format["locale"]));
    add("lang", text(&format["language"]));
    add("hour", if format["hourCycle"] == "h12" { "12" } else { "24" }.into());
    add("temp", if format["temperatureUnit"] == "fahrenheit" { "f" } else { "c" }.into());
    add("date_style", text(&format["dateStyle"]));
    add("week_start", text(&format["firstWeekday"]));

    if let Some(groups) = system.as_object() {
        for (group, fields) in groups.iter().filter(|(group, _)| *group != "updatedAt") {
            if let Some(fields) = fields.as_object() {
                flatten(fields, &format!("deskweb_{}", snake_case(group)), &mut items);
            }
        }
    }
    items
}

/// Objetos aninhados viram `_`, listas de valores viram "a,b,c" e listas de objetos ficam só no JavaScript.
fn flatten(object: &Map<String, Value>, prefix: &str, items: &mut Vec<(String, String)>) {
    for (key, value) in object {
        let name = format!("{prefix}_{}", snake_case(key));
        match value {
            Value::Object(fields) => flatten(fields, &name, items),
            Value::Array(list) if list.iter().any(|v| v.is_object() || v.is_array()) => {}
            Value::Null => {}
            _ => items.push((name, text(value))),
        }
    }
}

fn text(value: &Value) -> String {
    match value {
        Value::Bool(on) => if *on { "1" } else { "0" }.into(),
        Value::String(text) => text.clone(),
        Value::Array(list) => list.iter().map(text).collect::<Vec<_>>().join(","),
        Value::Number(number) => match number.as_f64() {
            Some(n) if number.is_f64() && n.fract() != 0.0 => format!("{n:.2}"),
            Some(n) if number.is_f64() => format!("{n:.0}"),
            _ => number.to_string(),
        },
        Value::Null | Value::Object(_) => String::new(),
    }
}

/// camelCase vira snake_case, com siglas como uma palavra: `localIP` vira `local_ip`.
fn snake_case(key: &str) -> String {
    let chars: Vec<char> = key.chars().collect();
    let mut result = String::new();
    for (i, &c) in chars.iter().enumerate() {
        if c.is_uppercase() && i > 0 {
            let previous = chars[i - 1];
            let next_is_lower = chars.get(i + 1).is_some_and(|n| n.is_lowercase());
            if previous.is_lowercase() || previous.is_numeric() || (previous.is_uppercase() && next_is_lower) {
                result.push('_');
            }
        }
        result.extend(c.to_lowercase());
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::fixture;
    use serde_json::json;

    #[test]
    fn matches_the_contract() {
        let items = parameters(&fixture("context-windows"), &fixture("system-windows"));
        let count = items.len();
        let object: Map<String, Value> = items.into_iter().map(|(name, value)| (name, value.into())).collect();
        assert_eq!(object.len(), count, "nome repetido");
        assert_eq!(Value::Object(object), fixture("url-windows"));
    }

    #[test]
    fn names_and_values_follow_the_mac() {
        for (key, expected) in [("localIP", "local_ip"), ("ipAddress", "ip_address"), ("swapTotal", "swap_total")] {
            assert_eq!(snake_case(key), expected);
        }
        for (value, expected) in [(json!(true), "1"), (json!(23.456), "23.46"), (json!(8000.0), "8000"), (json!([40, 12.5]), "40,12.50")] {
            assert_eq!(text(&value), expected);
        }
    }
}
