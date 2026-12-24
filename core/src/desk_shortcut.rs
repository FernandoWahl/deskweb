//! Atalho na mesa: um app, uma pasta ou um arquivo (DeskShortcut.swift). Fica na grade como um widget: `deskweb.app`,
//! `deskweb.folder` ou `deskweb.file`, com o caminho em `options.path`.

use crate::widgets::{Placement, Size, Sizes};
use serde::Serialize;
use serde_json::json;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    App,
    Folder,
    File,
}

/// De 1 × 1 a 2 × 2 quadros.
pub const SIZES: Sizes = Sizes { default: Size { w: 1, h: 1 }, min: Size { w: 1, h: 1 }, max: Size { w: 2, h: 2 } };

impl Kind {
    pub const ALL: [Self; 3] = [Self::App, Self::Folder, Self::File];

    pub fn widget(self) -> &'static str {
        match self {
            Self::App => "deskweb.app",
            Self::Folder => "deskweb.folder",
            Self::File => "deskweb.file",
        }
    }

    pub fn of(widget: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|kind| kind.widget() == widget)
    }

    pub fn new(path: &str, is_folder: bool) -> Self {
        match is_folder {
            true => Self::Folder,
            false if is_program(path) => Self::App,
            false => Self::File,
        }
    }
}

/// No Windows um app é o programa, ou o atalho dele no menu Iniciar.
fn is_program(path: &str) -> bool {
    let extension = path.rsplit('.').next().unwrap_or_default().to_lowercase();
    ["exe", "lnk", "appref-ms"].contains(&extension.as_str())
}

pub fn placement(path: &str, kind: Kind, spot: (i64, i64)) -> Placement {
    let options = json!({ "path": path }).as_object().cloned();
    Placement { options, ..Placement::new(kind.widget(), spot, SIZES.default) }
}

/// Caminho do atalho; nada quando não é um.
pub fn path(item: &Placement) -> Option<&str> {
    Kind::of(&item.widget)?;
    item.options.as_ref()?.get("path")?.as_str().filter(|path| !path.is_empty())
}

/// Nome mostrado: o do arquivo, sem a extensão dos programas.
pub fn name(path: &str) -> &str {
    let last = path.trim_end_matches(['\\', '/']).rsplit(['\\', '/']).next().unwrap_or(path);
    match last.rsplit_once('.') {
        Some((name, _)) if is_program(last) => name,
        _ => last,
    }
}

/// O que a página recebe para desenhar.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Tile {
    pub kind: Kind,
    pub name: String,
    /// `data:image/png;base64,…`; nada quando o caminho não existe mais.
    pub icon: Option<String>,
    pub missing: bool,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shortcuts_keep_the_path_and_show_a_short_name() {
        let chrome = r"C:\Program Files\Google\chrome.exe";
        let item = placement(chrome, Kind::new(chrome, false), (2, 1));
        assert_eq!((item.widget.as_str(), path(&item), Kind::of(&item.widget)), ("deskweb.app", Some(chrome), Some(Kind::App)));
        assert_eq!(path(&Placement { widget: "user:nota".into(), ..item }), None);
        assert_eq!((Kind::new(r"C:\a.b", true), Kind::new("nota.txt", false)), (Kind::Folder, Kind::File));
        assert_eq!((name(chrome), name(r"C:\Users\ana\"), name(r"D:\nota.txt"), name(r"C:\")), ("chrome", "ana", "nota.txt", "C:"));
    }
}
