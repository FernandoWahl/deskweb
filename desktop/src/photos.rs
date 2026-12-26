//! Fotos e vídeos do computador como fundo: entrega os arquivos às páginas (MediaServer.swift) e atende o campo dos ajustes.

use crate::engine::Engine;
use crate::native::{self, dialog};
use crate::texts::t;
use deskweb_core::media_files::{self, IMAGES, VIDEOS};
use serde_json::{Value, json};
use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::path::Path;
use std::sync::Arc;
use tauri::http::{Request, Response, StatusCode, header};
use tauri::{AppHandle, Manager, State, UriSchemeResponder, WebviewWindow};

/// Papel de parede que mostra fotos e vídeos, e a opção dele com a lista.
pub const WALLPAPER: (&str, &str) = ("fotos-e-videos", "arquivos");
/// Começo do nome das janelas com a página padrão. As que mostram um site têm outro: um site nunca lê arquivos daqui.
pub const PAGE: &str = "tela-";
/// O vídeo pede "daqui até o fim"; cada resposta leva só um pedaço, para não carregar o arquivo inteiro.
const CHUNK: u64 = 4 << 20;

type Body = Response<Vec<u8>>;

pub fn serve(app: &AppHandle, window: &str, request: Request<Vec<u8>>, responder: UriSchemeResponder) {
    let (app, window) = (app.clone(), window.to_owned());
    std::thread::spawn(move || {
        let allowed = |path: &str| {
            let on_desk = window.starts_with(PAGE) && media_files::is_chosen(path, &app.state::<Arc<Engine>>().media_sources());
            on_desk || window == "ajustes" // a janela do app mostra a miniatura antes de salvar
        };
        let path = media_files::requested(request.uri().path()).filter(|path| allowed(path));
        let asked = request.headers().get(header::RANGE).and_then(|r| r.to_str().ok());
        responder.respond(path.and_then(|path| read(&path, asked).ok()).unwrap_or_else(|| empty(StatusCode::NOT_FOUND)));
    });
}

fn empty(status: StatusCode) -> Body {
    let mut response = Body::default();
    *response.status_mut() = status;
    response
}

fn read(path: &str, asked: Option<&str>) -> Result<Body, Box<dyn std::error::Error>> {
    let mut file = File::open(path)?;
    let size = file.metadata()?.len();
    let response = Response::builder().header(header::CONTENT_TYPE, media_files::content_type(path)).header(header::ACCEPT_RANGES, "bytes");
    let Some(asked) = asked else {
        let mut body = Vec::new();
        file.read_to_end(&mut body)?;
        return Ok(response.body(body)?);
    };
    let Some(range) = media_files::range(asked, size) else { return Ok(empty(StatusCode::RANGE_NOT_SATISFIABLE)) };
    let (start, end) = (*range.start(), (*range.end()).min(range.start() + CHUNK - 1));
    file.seek(SeekFrom::Start(start))?;
    let mut body = Vec::new();
    file.take(end - start + 1).read_to_end(&mut body)?;
    let response = response.status(StatusCode::PARTIAL_CONTENT).header(header::CONTENT_RANGE, format!("bytes {start}-{end}/{size}"));
    Ok(response.body(body)?)
}

/// O que cada caminho da lista é agora, para o campo dos ajustes desenhar.
#[tauri::command(async)]
pub fn read_media(paths: Vec<String>) -> Vec<Value> {
    let describe = |path: String| {
        let (exists, folder) = (Path::new(&path).exists(), Path::new(&path).is_dir());
        let count = if folder { media_files::expand(std::slice::from_ref(&path)).len() } else { 0 };
        let name = Path::new(&path).file_name().map_or(path.clone(), |n| n.to_string_lossy().into_owned());
        let (url, video) = (media_files::address(&path), media_files::is_video(&path));
        json!({ "path": path, "name": name, "url": url, "video": video, "folder": folder, "count": count, "missing": !exists })
    };
    paths.into_iter().map(describe).collect()
}

#[tauri::command(async)]
pub fn choose_media(window: WebviewWindow, engine: State<'_, Arc<Engine>>, folder: bool) -> Result<Vec<String>, String> {
    let owner = native::window_handle(&window);
    let chosen = if folder {
        dialog::open_folder(owner)?.into_iter().collect()
    } else {
        let extension = IMAGES.iter().chain(&VIDEOS).copied().collect::<Vec<_>>().join(";*.");
        dialog::open_files(owner, dialog::FileKind { name: t(&engine.language(), "Fotos e vídeos"), extension: &extension })?
    };
    Ok(chosen.iter().map(|path| path.to_string_lossy().into_owned()).collect())
}

/// Uma foto, um vídeo ou uma pasta: o que o campo dos ajustes aceita.
pub fn is_accepted(path: &Path) -> bool {
    path.is_dir() || media_files::is_media(&path.to_string_lossy())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn responde_o_arquivo_inteiro_ou_o_trecho_pedido() {
        let path = std::env::temp_dir().join(format!("deskweb-photos-{}.png", std::process::id()));
        std::fs::write(&path, b"0123456789").unwrap();
        let text = path.to_string_lossy();
        let whole = read(&text, None).unwrap();
        assert_eq!((whole.status(), whole.body().as_slice()), (StatusCode::OK, b"0123456789".as_slice()));
        let part = read(&text, Some("bytes=2-4")).unwrap();
        assert_eq!((part.status(), part.body().as_slice()), (StatusCode::PARTIAL_CONTENT, b"234".as_slice()));
        assert_eq!(part.headers()[header::CONTENT_RANGE], "bytes 2-4/10");
        assert_eq!(read(&text, Some("bytes=20-")).unwrap().status(), StatusCode::RANGE_NOT_SATISFIABLE);
        std::fs::remove_file(&path).unwrap();
        assert!(read(&text, None).is_err());
    }
}
