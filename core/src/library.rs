//! Pasta com os arquivos de widget ou de papel de parede da pessoa. O que veio da galeria fica anotado em `galeria.json`.

use crate::backup::{BackupFiles, is_safe};
use crate::settings::write_atomically;
use serde_json::Value;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::{fs, io};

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
}
