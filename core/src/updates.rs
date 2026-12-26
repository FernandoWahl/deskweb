//! Versões e releases do GitHub (Updates.swift). O mesmo repositório publica o app do Mac: aqui só conta o release que
//! traz o instalador do Windows.

use crate::http::{FetchError, Http, Request};
use crate::time::Seconds;
use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use ed25519_dalek::{Signature, VerifyingKey};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use std::cmp::Ordering;

pub const REPOSITORY: &str = "FernandoWahl/deskweb";
/// Confere a assinatura das atualizações (scripts/sign-update.swift). A mesma do Info.plist.
pub const UPDATE_KEY: &str = "tk0CmW4ANA0S6gKEP+RRqxQ861Fm9Lr7RzaFhBgUrao=";
/// Uma vez por dia basta: o GitHub limita a 60 consultas por hora sem login.
const INTERVAL: Seconds = 24 * 60 * 60;

/// "v0.13.0", "0.13", "1.0.0-beta.2"
#[derive(Clone, Debug)]
pub struct Version {
    parts: Vec<u64>,
    /// "beta.2"; vem antes da mesma versão sem ele.
    prerelease: Option<String>,
}

impl Version {
    pub fn parse(text: &str) -> Option<Self> {
        let text = text.trim();
        let text = text.strip_prefix(['v', 'V']).unwrap_or(text);
        let (numbers, prerelease) = text.split_once('-').map_or((text, None), |(n, p)| (n, Some(p.to_owned())));
        let parts: Vec<u64> = numbers.split('.').map(|n| n.parse().ok()).collect::<Option<_>>()?;
        (parts.len() <= 4).then_some(Self { parts, prerelease })
    }
}

impl std::fmt::Display for Version {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        let numbers: Vec<String> = self.parts.iter().map(u64::to_string).collect();
        write!(f, "{}", numbers.join("."))?;
        self.prerelease.as_ref().map_or(Ok(()), |p| write!(f, "-{p}"))
    }
}

impl Ord for Version {
    fn cmp(&self, other: &Self) -> Ordering {
        let part = |v: &Self, i: usize| v.parts.get(i).copied().unwrap_or(0);
        (0..self.parts.len().max(other.parts.len()))
            .map(|i| part(self, i).cmp(&part(other, i)))
            .find(|o| o.is_ne())
            .unwrap_or_else(|| match (&self.prerelease, &other.prerelease) {
                (None, None) => Ordering::Equal,
                (None, Some(_)) => Ordering::Greater,
                (Some(_), None) => Ordering::Less,
                (Some(a), Some(b)) => compare_prerelease(a, b),
            })
    }
}

/// "beta.10" depois de "beta.9".
fn compare_prerelease(a: &str, b: &str) -> Ordering {
    let compare = |(a, b): (&str, &str)| match (a.parse::<u64>(), b.parse::<u64>()) {
        (Ok(a), Ok(b)) => a.cmp(&b),
        _ => a.cmp(b),
    };
    let by_part = a.split('.').zip(b.split('.')).map(compare).find(|o| o.is_ne());
    by_part.unwrap_or_else(|| a.split('.').count().cmp(&b.split('.').count()))
}

impl PartialOrd for Version {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl PartialEq for Version {
    fn eq(&self, other: &Self) -> bool {
        self.cmp(other).is_eq()
    }
}

impl Eq for Version {}

#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub struct Release {
    pub tag_name: String,
    pub html_url: String,
    pub body: Option<String>,
    #[serde(default)]
    draft: bool,
    #[serde(default)]
    prerelease: bool,
    #[serde(default)]
    assets: Vec<Asset>,
}

#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
struct Asset {
    name: String,
}

impl Release {
    pub fn version(&self) -> Option<Version> {
        Version::parse(&self.tag_name)
    }

    /// Serve para quem roda `current` no Windows?
    fn is_newer(&self, current: &str) -> bool {
        let has_installer = self.assets.iter().any(|a| a.name.ends_with("-setup.exe"));
        let newer = || Version::parse(current).is_none_or(|running| self.version().is_some_and(|latest| latest > running));
        !self.draft && !self.prerelease && has_installer && newer()
    }
}

/// Foi assinado por quem publica o DeskWeb? O nome entra na conta: um instalador antigo não passa por versão nova.
pub fn is_genuine(file: &str, data: &[u8], signature: &str, key: &str) -> bool {
    let bytes = |text: &str| BASE64_STANDARD.decode(text.trim()).ok();
    let key = bytes(key).and_then(|k| VerifyingKey::from_bytes(&k.try_into().ok()?).ok());
    let signature = bytes(signature).and_then(|s| Signature::from_slice(&s).ok());
    let hash: String = Sha256::digest(data).iter().map(|byte| format!("{byte:02x}")).collect();
    key.zip(signature).is_some_and(|(key, signature)| key.verify_strict(format!("{file}\n{hash}\n").as_bytes(), &signature).is_ok())
}

/// O release que atualiza `current`; nada quando ela já é a mais recente.
pub fn newer_release(http: &dyn Http, current: &str) -> Result<Option<Release>, FetchError> {
    let release = release(http, "latest")?;
    Ok(release.filter(|release| release.is_newer(current)))
}

/// As notas da versão `current`.
pub fn release_of(http: &dyn Http, current: &str) -> Result<Option<Release>, FetchError> {
    release(http, &format!("tags/v{current}"))
}

/// Nada quando o release não existe.
fn release(http: &dyn Http, which: &str) -> Result<Option<Release>, FetchError> {
    let url = format!("https://api.github.com/repos/{REPOSITORY}/releases/{which}");
    let response = http.send(&Request::get(url).header("Accept", "application/vnd.github+json"))?;
    if response.status == 404 {
        return Ok(None);
    }
    serde_json::from_slice(&response.success()?).map(Some).map_err(|_| FetchError::InvalidResponse)
}

pub fn is_due(last_check: Option<Seconds>, now: Seconds) -> bool {
    last_check.is_none_or(|last| last > now || now - last >= INTERVAL)
}

/// Mostrar "O que há de novo": só depois de atualizar. Na primeira instalação não há o que comparar.
pub fn was_updated(last_seen: Option<&str>, current: &str) -> bool {
    let seen = last_seen.and_then(Version::parse);
    seen.zip(Version::parse(current)).is_some_and(|(seen, running)| running > seen)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::http::Response;

    struct Fake(u16, &'static str);

    impl Http for Fake {
        fn send(&self, _: &Request) -> Result<Response, FetchError> {
            Ok(Response { status: self.0, body: self.1.into(), ..Response::default() })
        }
    }

    #[test]
    fn versions_are_ordered_like_on_the_mac() {
        let sorted = ["0.9", "0.13.0-beta.2", "0.13.0-beta.10", "v0.13.0", "0.13.1", "1.0.0"];
        for pair in sorted.windows(2) {
            assert!(Version::parse(pair[0]) < Version::parse(pair[1]), "{pair:?}");
        }
        assert_eq!(Version::parse("0.13"), Version::parse("V0.13.0"));
        assert_eq!(Version::parse("v0.13.0-beta.2").unwrap().to_string(), "0.13.0-beta.2");
        for invalid in ["", "main", "1.2.3.4.5", "1..2"] {
            assert!(Version::parse(invalid).is_none(), "{invalid}");
        }
    }

    #[test]
    fn only_a_release_with_the_windows_installer_counts() {
        let windows = r#"{"tag_name":"v0.33.0","html_url":"u","body":null,"assets":[{"name":"DeskWeb-0.33.0-setup.exe"}]}"#;
        let mac = r#"{"tag_name":"v0.33.0","html_url":"u","body":null,"assets":[{"name":"DeskWeb.dmg"}]}"#;
        assert_eq!(newer_release(&Fake(200, windows), "0.32.2").unwrap().unwrap().tag_name, "v0.33.0");
        assert_eq!(newer_release(&Fake(200, windows), "0.33.0"), Ok(None));
        assert_eq!(newer_release(&Fake(200, mac), "0.32.2"), Ok(None));
        assert_eq!(newer_release(&Fake(404, ""), "0.32.2"), Ok(None));
        assert_eq!(newer_release(&Fake(500, ""), "0.32.2"), Err(FetchError::Unavailable));
        assert_eq!(newer_release(&Fake(200, "x"), "0.32.2"), Err(FetchError::InvalidResponse));
    }

    #[test]
    fn checks_once_a_day_and_shows_notes_after_an_update() {
        assert!(is_due(None, 100));
        assert!(!is_due(Some(100), 100 + INTERVAL - 1));
        assert!(is_due(Some(100), 100 + INTERVAL));
        assert!(is_due(Some(200), 100), "relógio que voltou");
        assert!(!was_updated(None, "0.33.0"));
        assert!(!was_updated(Some("0.33.0"), "0.33.0"));
        assert!(was_updated(Some("0.32.2"), "0.33.0"));
    }

    #[test]
    fn so_o_arquivo_assinado_com_o_nome_assinado_passa() {
        let example: serde_json::Value = serde_json::from_str(include_str!("../../contract/fixtures/update-signature.json")).unwrap();
        let field = |name: &str| example[name].as_str().unwrap().to_owned();
        let (file, data, signature, key) = (field("file"), field("data").into_bytes(), field("signature"), field("key"));
        assert!(is_genuine(&file, &data, &format!("{signature}\n"), &key));
        assert!(!is_genuine("DeskWeb-10.0.0-setup.exe", &data, &signature, &key), "versão antiga renomeada");
        assert!(!is_genuine(&file, b"outro", &signature, &key));
        assert!(!is_genuine(&file, &data, "Not Found", &key));
        assert!(!is_genuine(&file, &data, &signature, UPDATE_KEY));
    }

    #[test]
    fn mac_e_windows_conferem_a_mesma_chave() {
        assert!(include_str!("../../Resources/Info.plist").contains(&format!("<key>DeskWebUpdateKey</key><string>{UPDATE_KEY}</string>")));
    }

    #[test]
    fn mac_e_windows_andam_na_mesma_versao() {
        let mac = format!("<key>CFBundleShortVersionString</key><string>{}</string>", env!("CARGO_PKG_VERSION"));
        assert!(include_str!("../../Resources/Info.plist").contains(&mac), "suba a versão no Info.plist e no Cargo.toml");
    }
}
