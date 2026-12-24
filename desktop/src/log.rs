//! Registro em arquivo: é por ele que se sabe o que aconteceu nos testes numa máquina sem terminal.

use std::fs::{create_dir_all, File, OpenOptions};
use std::io::Write;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::Instant;

pub struct Log {
    file: Mutex<Option<File>>,
    pub folder: PathBuf,
    started: Instant,
}

impl Log {
    /// Começa um registro novo a cada abertura. Sem acesso ao arquivo, segue só no terminal.
    pub fn open(folder: PathBuf) -> Self {
        let file = create_dir_all(&folder).and_then(|_| {
            OpenOptions::new().create(true).write(true).truncate(true).open(folder.join("deskweb.log"))
        });
        if let Err(error) = &file {
            eprintln!("sem registro em {}: {error}", folder.display());
        }
        Self { file: Mutex::new(file.ok()), folder, started: Instant::now() }
    }

    pub fn write(&self, message: &str) {
        let line = format!("[{:>8.1}s] {message}", self.started.elapsed().as_secs_f32());
        eprintln!("{line}");
        if let Ok(mut file) = self.file.lock()
            && let Some(file) = file.as_mut()
            && let Err(error) = writeln!(file, "{line}")
        {
            eprintln!("falha ao gravar o registro: {error}");
        }
    }
}
