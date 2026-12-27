//! Fotos e vídeos do computador usados como fundo (MediaFiles.swift). A opção guarda os caminhos dos arquivos e das pastas;
//! a página recebe endereços que o app só atende para o que está nessa lista.

use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, percent_decode_str, utf8_percent_encode};
use std::collections::{HashMap, HashSet};
use std::ops::RangeInclusive;
use std::path::{Component, Path};
use std::sync::Mutex;
use std::time::SystemTime;

pub const SCHEME: &str = "deskweb-media";
/// Papel de parede que mostra fotos e vídeos, e a opção dele com a lista.
pub const WALLPAPER: (&str, &str) = ("fotos-e-videos", "arquivos");
pub const IMAGES: [&str; 6] = ["jpg", "jpeg", "png", "webp", "gif", "avif"];
pub const VIDEOS: [&str; 3] = ["mp4", "m4v", "webm"];
/// Uma pasta com a vida inteira de fotos não pode deixar a página lenta.
const LIMIT: usize = 2000;
/// O WebView2 atende o endereço de um app por `http`, com o nome dele no lugar do site.
const BASE: &str = if cfg!(windows) { "http://deskweb-media.localhost/" } else { "deskweb-media://localhost/" };
const ESCAPED: &AsciiSet = &NON_ALPHANUMERIC.remove(b'-').remove(b'_').remove(b'.').remove(b'~');

fn extension(path: &str) -> String {
    Path::new(path).extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default()
}

pub fn is_video(path: &str) -> bool {
    VIDEOS.contains(&extension(path).as_str())
}

pub fn is_media(path: &str) -> bool {
    is_video(path) || IMAGES.contains(&extension(path).as_str())
}

/// Os arquivos de `sources` que existem agora, sem repetir. De uma pasta entram os dela, por nome, sem as subpastas.
pub fn expand(sources: &[String]) -> Vec<String> {
    let mut seen = HashSet::new();
    let found = sources.iter().flat_map(|source| match Path::new(source).metadata() {
        Ok(about) if about.is_dir() => contents(source, about.modified().ok()),
        Ok(_) => vec![source.clone()],
        Err(_) => Vec::new(),
    });
    found.filter(|path| is_media(path) && seen.insert(path.clone())).take(LIMIT).collect()
}

type Read = (SystemTime, Vec<String>);

/// O contexto da página é montado várias vezes por minuto; a data da pasta muda quando entra ou sai um arquivo.
fn contents(folder: &str, date: Option<SystemTime>) -> Vec<String> {
    static READ: Mutex<Option<HashMap<String, Read>>> = Mutex::new(None);
    let mut read = READ.lock().unwrap();
    let read = read.get_or_insert_default();
    if let Some((known, files)) = read.get(folder)
        && Some(*known) == date
    {
        return files.clone();
    }
    let entries = std::fs::read_dir(folder).into_iter().flatten().flatten(); // sem permissão: como vazia
    let names = entries.map(|e| e.file_name().to_string_lossy().into_owned());
    let mut names: Vec<_> = names.filter(|n| !n.starts_with('.') && is_media(n)).collect();
    // shortcut: "foto 10" vem antes de "foto 2"; comparar os números quando alguém reclamar da ordem da lista.
    names.sort_by_key(|n| n.to_lowercase());
    let files: Vec<_> = names.iter().map(|n| Path::new(folder).join(n).to_string_lossy().into_owned()).collect();
    if let Some(date) = date {
        read.insert(folder.to_owned(), (date, files.clone()));
    }
    files
}

pub fn address(path: &str) -> String {
    format!("{BASE}{}", utf8_percent_encode(path, ESCAPED))
}

/// Caminho do endereço pedido (`/` e o resto escapado), só quando é uma foto ou um vídeo.
pub fn requested(address_path: &str) -> Option<String> {
    let path = percent_decode_str(address_path.strip_prefix('/')?).decode_utf8().ok()?.into_owned();
    let plain = Path::new(&path).components().all(|c| !matches!(c, Component::ParentDir));
    (plain && is_media(&path)).then_some(path)
}

/// É um dos escolhidos, ou está direto numa das pastas escolhidas?
pub fn is_chosen(path: &str, sources: &[String]) -> bool {
    let folder = Path::new(path).parent();
    sources.iter().any(|source| source == path || Some(Path::new(source)) == folder)
}

/// Trecho pedido no cabeçalho `Range`; nada quando não vale para o arquivo.
pub fn range(header: &str, size: u64) -> Option<RangeInclusive<u64>> {
    let last = size.checked_sub(1)?;
    let (start, end) = header.strip_prefix("bytes=")?.split_once('-')?;
    if start.is_empty() {
        let tail: u64 = end.parse().ok().filter(|tail| *tail > 0)?;
        return Some(size.saturating_sub(tail)..=last);
    }
    let start: u64 = start.parse().ok()?;
    let end = if end.is_empty() { last } else { end.parse::<u64>().ok()?.min(last) };
    (start <= end).then_some(start..=end)
}

pub fn content_type(path: &str) -> String {
    match extension(path).as_str() {
        "jpg" | "jpeg" => "image/jpeg".into(),
        "mp4" | "m4v" => "video/mp4".into(),
        "webm" => "video/webm".into(),
        other => format!("image/{other}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn folder() -> std::path::PathBuf {
        let folder = std::env::temp_dir().join(format!("deskweb-media-{}", std::process::id()));
        std::fs::create_dir_all(folder.join("sub")).unwrap();
        for name in ["b.jpg", "c.PNG", "a.mp4", "nota.txt", ".oculto.png", "sub/d.png"] {
            std::fs::write(folder.join(name), "x").unwrap();
        }
        folder
    }

    #[test]
    fn uma_pasta_vira_os_arquivos_dela_sem_repetir_nem_os_que_faltam() {
        let folder = folder();
        let at = |name: &str| folder.join(name).to_string_lossy().into_owned();
        let sources = [at("b.jpg"), folder.to_string_lossy().into_owned(), at("sumiu.jpg"), at("nota.txt")];
        assert_eq!(expand(&sources), [at("b.jpg"), at("a.mp4"), at("c.PNG")]);
        std::fs::remove_dir_all(folder).unwrap();
        assert!(expand(&sources).is_empty());
    }

    #[test]
    fn so_atende_o_que_foi_escolhido() {
        let path = "/fotos/férias #1?.jpg";
        let asked = address(path);
        assert_eq!(requested(asked.strip_prefix(BASE.trim_end_matches('/')).unwrap()).as_deref(), Some(path));
        assert!(is_chosen(path, &["/fotos".into()]) && is_chosen(path, &[path.into()]));
        assert!(!is_chosen(path, &[]) && !is_chosen("/fotos/sub/a.jpg", &["/fotos".into()]));
        for bad in ["/%2Ffotos%2F..%2Fx.jpg", "/%2Ffotos%2Fnota.txt", "/%FF.jpg", ""] {
            assert_eq!(requested(bad), None, "{bad}");
        }
    }

    #[test]
    fn trechos() {
        assert_eq!(range("bytes=0-1", 10), Some(0..=1));
        assert_eq!(range("bytes=4-", 10), Some(4..=9));
        assert_eq!(range("bytes=2-99", 10), Some(2..=9));
        assert_eq!(range("bytes=-3", 10), Some(7..=9));
        for bad in ["bytes=10-", "bytes=5-2", "bytes=-0", "bytes=a-b", "bytes=0-1,4-5", "0-1", "bytes=-"] {
            assert_eq!(range(bad, 10), None, "{bad}");
        }
        assert_eq!(range("bytes=0-", 0), None);
    }
}
