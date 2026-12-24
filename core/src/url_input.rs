//! Converte o que a pessoa digitou numa URL carregável. Mesmas regras de `URLInput.swift`, mais os caminhos do Windows.

use url::Url;

/// Aceita URL completa (http, https ou file), domínio sem esquema, host local com porta e caminho de arquivo.
/// `home` é a pasta que substitui o `~`.
pub fn normalize(text: &str, home: Option<&str>) -> Option<Url> {
    let text = text.trim();
    if text.is_empty() {
        return None;
    }
    if text.starts_with(['~', '/', '\\']) || has_drive(text) {
        return file_url(&file_path(text, home)?);
    }
    if let Ok(url) = Url::parse(text)
        && (url.scheme() == "file" || (["http", "https"].contains(&url.scheme()) && url.has_host()))
    {
        return Some(url);
    }
    if text.contains("://") {
        return None;
    }
    let scheme = if is_local_host(text) { "http" } else { "https" };
    Url::parse(&format!("{scheme}://{text}")).ok().filter(Url::has_host)
}

/// `C:\pasta\pagina.html`, `\\servidor\pasta`, `~\pagina.html` ou `/pasta/pagina.html`, com barras normais.
fn file_path(text: &str, home: Option<&str>) -> Option<String> {
    let path = text.replace('\\', "/");
    let Some(rest) = path.strip_prefix('~') else { return Some(path) };
    let rest = if rest.is_empty() { rest } else { rest.strip_prefix('/')? };
    Some(format!("{}/{rest}", home?.replace('\\', "/").trim_end_matches('/')))
}

fn has_drive(text: &str) -> bool {
    matches!(text.as_bytes(), [letter, b':', b'/' | b'\\', ..] if letter.is_ascii_alphabetic())
}

/// `?a=1` e `#x` no fim não fazem parte do nome do arquivo.
fn file_url(path: &str) -> Option<Url> {
    let (path, fragment) = path.split_once('#').map_or((path, None), |(p, f)| (p, Some(f)));
    let (path, query) = path.split_once('?').map_or((path, None), |(p, q)| (p, Some(q)));
    let path = path.replace('%', "%25");
    let address = match path.strip_prefix("//") {
        Some(share) => format!("file://{share}"),
        None => format!("file:///{}", path.trim_start_matches('/')),
    };
    let mut url = Url::parse(&address).ok()?;
    url.set_query(query);
    url.set_fragment(fragment);
    Some(url)
}

fn is_local_host(text: &str) -> bool {
    let host = text.split(['/', ':']).next().unwrap_or_default().to_lowercase();
    host == "localhost" || host.ends_with(".local") || host.parse::<std::net::Ipv4Addr>().is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn address(text: &str) -> Option<String> {
        normalize(text, Some(r"C:\Users\Ana")).map(String::from)
    }

    #[test]
    fn follows_the_rules_of_the_mac() {
        for (text, expected) in [
            ("https://lo.cafe/x?y=1", "https://lo.cafe/x?y=1"),
            (" http://example.com ", "http://example.com/"),
            ("example.com/page", "https://example.com/page"),
            ("localhost:5173", "http://localhost:5173/"),
            ("192.168.0.10:8080/a", "http://192.168.0.10:8080/a"),
            ("pc.local", "http://pc.local/"),
            ("/tmp/a.html", "file:///tmp/a.html"),
            ("file:///tmp/a.html", "file:///tmp/a.html"),
        ] {
            assert_eq!(address(text).as_deref(), Some(expected), "{text}");
        }
    }

    #[test]
    fn accepts_windows_paths() {
        for (text, expected) in [
            (r"C:\site\meu painel.html?a=1#x", "file:///C:/site/meu%20painel.html?a=1#x"),
            (r"~\a.html", "file:///C:/Users/Ana/a.html"),
            ("~/100%.html", "file:///C:/Users/Ana/100%25.html"),
            (r"\\servidor\pasta\a.html", "file://servidor/pasta/a.html"),
        ] {
            assert_eq!(address(text).as_deref(), Some(expected), "{text}");
        }
        assert_eq!(normalize("~/a.html", None), None);
    }

    #[test]
    fn refuses_what_is_not_an_address() {
        for text in ["  ", "tem espaço no meio", "javascript:alert(1)", "ftp://example.com", "https://"] {
            assert_eq!(address(text), None, "{text}");
        }
    }
}
