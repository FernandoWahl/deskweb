//! Pasta com os arquivos de widget ou de papel de parede da pessoa. O que veio da galeria fica anotado em `galeria.json`.

use crate::backup::{BackupFiles, is_safe};
use crate::settings::write_atomically;
use serde_json::Value;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::{fs, io};
use unicode_normalization::UnicodeNormalization;

const INSTALLS: &str = "galeria.json";

pub struct Library {
    pub folder: PathBuf,
    pub extension: &'static str,
}

impl Library {
    pub fn widgets(config: &Path) -> Self {
        Self { folder: config.join("widgets"), extension: ".widget.vue" }
    }

    pub fn wallpapers(config: &Path) -> Self {
        Self { folder: config.join("papeis-de-parede"), extension: ".wallpaper.vue" }
    }

    /// Nomes dos arquivos, em ordem. Sem a pasta, nada.
    pub fn names(&self) -> io::Result<Vec<String>> {
        let entries = match fs::read_dir(&self.folder) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Vec::new()),
            entries => entries?,
        };
        let mut names = Vec::new();
        for entry in entries {
            names.extend(entry?.file_name().into_string().ok().filter(|name| is_safe(name, self.extension)));
        }
        names.sort();
        Ok(names)
    }

    /// `<slug>.widget.vue`, ou `<slug>-2`, `-3`… se já existir.
    pub fn free_name(&self, name: &str) -> String {
        let slug = slug(name);
        let file = |suffix: String| format!("{slug}{suffix}{}", self.extension);
        let mut candidates = std::iter::once(file(String::new())).chain((2..).map(|n| file(format!("-{n}"))));
        candidates.find(|f| !self.folder.join(f).exists()).expect("sempre há um número livre")
    }

    pub fn installs(&self) -> io::Result<Vec<Value>> {
        match fs::read(self.folder.join(INSTALLS)) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(Vec::new()),
            text => Ok(serde_json::from_slice(&text?)?),
        }
    }

    pub fn set_installs(&self, installs: &[Value]) -> io::Result<()> {
        write_atomically(&self.folder.join(INSTALLS), &serde_json::to_vec_pretty(installs)?)
    }

    pub fn backup(&self) -> io::Result<BackupFiles> {
        let read = |name: String| fs::read(self.folder.join(&name)).map(|content| (name, content));
        let files: BTreeMap<_, _> = self.names()?.into_iter().map(read).collect::<io::Result<_>>()?;
        Ok(BackupFiles { files, installs: self.installs()? })
    }

    /// A pasta fica com exatamente estes arquivos (os de outro tipo não são tocados). Grava tudo antes de apagar.
    pub fn restore(&self, backup: &BackupFiles) -> io::Result<()> {
        for (name, content) in &backup.files {
            write_atomically(&self.folder.join(name), content)?;
        }
        for name in self.names()? {
            // O Windows não distingue maiúsculas no nome do arquivo.
            if !backup.files.keys().any(|kept| kept.to_lowercase() == name.to_lowercase()) {
                fs::remove_file(self.folder.join(name))?;
            }
        }
        self.set_installs(&backup.installs)
    }
}

/// "Viagem para Lisboa!" → "viagem-para-lisboa"
pub fn slug(text: &str) -> String {
    let plain = text.nfd().filter(|c| !unicode_normalization::char::is_combining_mark(*c)).collect::<String>().to_lowercase();
    let words: Vec<&str> = plain.split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty()).collect();
    let slug: String = words.join("-").chars().take(60).collect();
    if slug.is_empty() { "widget".into() } else { slug }
}

/// Nome do arquivo sem `.widget.vue`, `.wallpaper.vue` ou `.vue`.
pub fn base_name(file: &str) -> &str {
    let without = |suffix: &str| {
        let start = file.len().checked_sub(suffix.len())?;
        file.get(start..)?.eq_ignore_ascii_case(suffix).then(|| &file[..start])
    };
    without(".widget.vue").or_else(|| without(".wallpaper.vue")).or_else(|| without(".vue")).unwrap_or(file)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::TempFolder;
    use serde_json::json;

    #[test]
    fn restores_exactly_what_was_saved_and_keeps_other_files() {
        let folder = TempFolder::new();
        let library = Library::widgets(folder.path());
        assert_eq!(library.backup().unwrap(), BackupFiles::default());
        let backup = BackupFiles { files: [("a.widget.vue".to_owned(), b"1".to_vec())].into(), installs: vec![json!({ "id": "a" })] };
        library.restore(&backup).unwrap();
        for name in ["b.widget.vue", "notas.txt"] {
            fs::write(library.folder.join(name), "x").unwrap();
        }
        assert_eq!(library.names().unwrap(), ["a.widget.vue", "b.widget.vue"]);
        library.restore(&backup).unwrap();
        assert_eq!(library.backup().unwrap(), backup);
        assert!(library.folder.join("notas.txt").exists());
    }

    #[test]
    fn names_become_files() {
        assert_eq!(slug("Viagem para São João!"), "viagem-para-sao-joao");
        assert_eq!(slug("!!!"), "widget");
        assert_eq!((base_name("A.Widget.VUE"), base_name("a.vue"), base_name("ação")), ("A", "a", "ação"));
    }
}
