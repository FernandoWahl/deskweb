//! Arquivo aberto com dois cliques no Explorador. O Windows abre outra cópia do app, que deixa o caminho num recado para
//! a que já está rodando e sai.

use std::path::PathBuf;
use std::{env, fs};

fn note() -> Option<PathBuf> {
    // A mesma pasta de dados locais do app; aqui ainda não há app para perguntar.
    Some(PathBuf::from(env::var_os("LOCALAPPDATA")?).join("app.deskweb.desktop").join("abrir.txt"))
}

/// Guarda o arquivo recebido na linha de comando, se houver.
pub fn leave() {
    let Some(path) = env::args_os().nth(1).map(PathBuf::from).filter(|path| path.is_file()) else { return };
    let Some(note) = note() else { return };
    // Sem o recado, o app só abre os ajustes: a pessoa ainda pode escolher o arquivo por lá.
    let _ = note.parent().map(fs::create_dir_all);
    let _ = fs::write(note, path.to_string_lossy().as_bytes());
}

pub fn take() -> Option<PathBuf> {
    let note = note()?;
    let path = fs::read_to_string(&note).ok()?;
    let _ = fs::remove_file(note);
    Some(path.into())
}
