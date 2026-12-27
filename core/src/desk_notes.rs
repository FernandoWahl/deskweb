//! O que o agente precisa saber das telas: qual ele quis dizer e onde o pedido não aparece.
//! A mesma regra e os mesmos textos de `DeskNotes.swift`; aqui não há perfil por mesa.

use crate::context::Screen;
use crate::local_api::ActionResult;
use crate::profiles::ContentKind;

/// Tela por id, número (1 = principal) ou nome (o apelido, em `name`); sem nada, a principal.
pub fn find<'a>(wanted: Option<&str>, screens: &'a [Screen]) -> ActionResult<&'a Screen> {
    let first = screens.first().ok_or("No screens connected")?;
    let wanted = wanted.unwrap_or_default();
    let name = wanted.trim().to_lowercase();
    if name.is_empty() {
        return Ok(screens.iter().find(|s| s.index == 1).unwrap_or(first));
    }
    let exact = screens.iter().find(|s| s.id == wanted).or_else(|| screens.iter().find(|s| s.index.to_string() == wanted));
    if let Some(screen) = exact {
        return Ok(screen);
    }
    let named: Vec<_> = screens.iter().filter(|s| s.name.to_lowercase() == name).collect();
    if let [screen] = named[..] {
        return Ok(screen);
    }
    let problem = if named.is_empty() { "No screen" } else { "More than one screen is called" };
    let list: Vec<_> = screens.iter().map(|s| format!("{} ({})", s.index, s.name)).collect();
    Err(format!("{problem} {wanted}. Screens: {}", list.join(", ")))
}

/// Por que os widgets da tela não aparecem agora.
pub fn hidden(shows: ContentKind) -> Option<&'static str> {
    match shows {
        ContentKind::Site => Some("This screen shows a custom URL, so the widget is not visible until it goes back to the built-in page."),
        ContentKind::None => {
            Some("DeskWeb is set to show nothing on this screen, so the widget is not visible until that changes in Settings.")
        }
        ContentKind::Wallpaper | ContentKind::Media => None,
    }
}

/// Telas (número e perfil) com perfil fixo, que não trocam junto com o ativo.
pub fn unchanged(places: &[(usize, String)]) -> Option<String> {
    let list: Vec<_> = places.iter().map(|(screen, profile)| format!("screen {screen} ({profile})")).collect();
    (!list.is_empty()).then(|| format!("These have their own profile and did not change: {}.", list.join(", ")))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_the_screen_by_id_number_or_name() {
        let screen = |id: &str, index, name: &str| Screen { id: id.into(), name: name.into(), index };
        let screens = [screen("A", 1, "Mesa"), screen("B", 2, "TV da sala"), screen("C", 3, "1"), screen("D", 4, "LG"), screen("E", 5, "LG")];
        let id = |wanted| find(wanted, &screens).map(|s| s.id.as_str());
        for (wanted, expected) in [(None, "A"), (Some(""), "A"), (Some("B"), "B"), (Some("2"), "B"), (Some(" tv da SALA "), "B"), (Some("1"), "A")] {
            assert_eq!(id(wanted), Ok(expected));
        }
        assert!(id(Some("LG")).unwrap_err().contains("More than one"));
        assert!(id(Some("Sofá")).unwrap_err().contains("2 (TV da sala)"));
        assert!(find(None, &[]).is_err());
    }

    #[test]
    fn says_where_the_request_does_not_show() {
        assert_eq!((hidden(ContentKind::Wallpaper), hidden(ContentKind::Media)), (None, None));
        assert!(hidden(ContentKind::Site).unwrap().contains("custom URL") && hidden(ContentKind::None).unwrap().contains("nothing"));
        assert_eq!(unchanged(&[]), None);
        assert_eq!(unchanged(&[(2, "TV".into())]).unwrap(), "These have their own profile and did not change: screen 2 (TV).");
    }
}
