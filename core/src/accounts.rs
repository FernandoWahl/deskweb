//! Contas de serviços (Accounts.swift): endereço e chave cadastrados uma vez e escolhidos nas opções de cada widget.
//! Ficam nos ajustes do app; a página e os widgets nunca recebem a chave.

use crate::http::{FetchError, Http, Request, Response};
use crate::ntfy;
use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use percent_encoding::percent_decode_str;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use url::Url;

const MAX_BODY: usize = 256 * 1024;
const MAX_RESPONSE: usize = 5 * 1024 * 1024;
const MAX_PATH: usize = 2048;
/// O que o widget pode escolher: a chave nunca.
const ALLOWED_HEADERS: [&str; 2] = ["content-type", "accept"];
/// O que ele vê da resposta: limite de consultas e paginação.
const EXPOSED_HEADERS: [&str; 7] =
    ["content-type", "link", "x-ratelimit-remaining", "x-ratelimit-reset", "x-total", "x-total-pages", "x-next-page"];
const DEFAULT_CARD_MINUTES: u32 = 60;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Service {
    Github,
    Gitlab,
    Kanbanize,
    Ntfy,
    OpenGym,
    OpenNutrition,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Account {
    pub id: String,
    pub service: Service,
    pub name: String,
    pub url: String,
    pub key: String,
    /// Só no ntfy: tópicos assinados ("alertas, backup"), cada mensagem vira card em Avisos na mesa.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub topics: Option<String>,
    /// Só no ntfy: minutos que o card fica na mesa; 0 = até ser tirado; sem valor, o padrão.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub card_minutes: Option<u32>,
}

impl Service {
    pub fn title(self) -> &'static str {
        match self {
            Self::Github => "GitHub",
            Self::Gitlab => "GitLab",
            Self::Kanbanize => "Kanbanize",
            Self::Ntfy => "ntfy",
            Self::OpenGym => "openGym",
            Self::OpenNutrition => "openNutrition",
        }
    }

    /// Cabeçalho da chave. No ntfy, `usuário:senha` vai como Basic; um token (`tk_…`), como Bearer.
    fn key_header(self, key: &str) -> (&'static str, String) {
        match self {
            Self::Kanbanize => ("apikey", key.to_owned()),
            Self::Ntfy if key.contains(':') => ("Authorization", format!("Basic {}", BASE64_STANDARD.encode(key))),
            _ => ("Authorization", format!("Bearer {key}")),
        }
    }

    fn test_path(self) -> &'static str {
        match self {
            Self::Github => "/user",
            Self::Gitlab => "/api/v4/user",
            Self::Kanbanize => "/api/v2/me",
            Self::Ntfy => "/v1/account",
            Self::OpenGym => "/api/token/me",
            Self::OpenNutrition => "/api/v1/integration/summary?from=2026-01-01&to=2026-01-01", // o token só abre o resumo
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RequestError {
    /// O endereço da conta.
    Address,
    /// Fora da API do serviço.
    Path,
    Method,
    Body,
}

impl RequestError {
    /// `error.code` e mensagem que o widget recebe.
    fn describe(self) -> (&'static str, &'static str) {
        match self {
            Self::Address => ("account-address", "o endereço da conta é inválido"),
            Self::Path => ("path", "caminho fora da API do serviço"),
            Self::Method => ("method", "só GET e POST"),
            Self::Body => ("body", "corpo maior que 256 KB"),
        }
    }
}

impl Account {
    /// Sem barra no fim; só http ou https com servidor.
    pub fn base_url(&self) -> Option<String> {
        let url = Url::parse(self.url.trim()).ok()?;
        let plain = url.query().is_none() && url.fragment().is_none() && url.username().is_empty() && url.password().is_none();
        let served = matches!(url.scheme(), "http" | "https") && url.host_str().is_some_and(|host| !host.is_empty());
        (plain && served).then(|| url.as_str().trim_end_matches('/').to_owned())
    }

    /// Tópicos assinados; nenhum fora do ntfy.
    pub fn ntfy_topics(&self) -> Vec<String> {
        let topics = self.topics.as_deref().filter(|_| self.service == Service::Ntfy);
        topics.map(ntfy::topics).unwrap_or_default()
    }

    /// Segundos que o card de uma mensagem fica na mesa; nada = até ser tirado.
    pub fn card_ttl(&self) -> Option<f64> {
        let minutes = self.card_minutes.unwrap_or(DEFAULT_CARD_MINUTES);
        (minutes > 0).then(|| f64::from(minutes) * 60.0)
    }

    /// "••••3f9a"
    pub fn masked_key(&self) -> String {
        let key: Vec<char> = self.key.trim().chars().collect();
        if key.is_empty() { String::new() } else { format!("••••{}", key[key.len().saturating_sub(4)..].iter().collect::<String>()) }
    }

    /// Como é gravada: sem espaços em volta, com nome ("GitHub · github.com") e só os tópicos que valem.
    pub fn normalized(self) -> Self {
        let url = self.base_url();
        let host = url.as_deref().and_then(|u| Url::parse(u).ok()).and_then(|u| u.host_str().map(str::to_owned));
        let suggested = host.map_or(self.service.title().to_owned(), |host| format!("{} · {host}", self.service.title()));
        let topics = self.ntfy_topics();
        Self {
            name: Some(self.name.trim()).filter(|n| !n.is_empty()).map_or(suggested, str::to_owned),
            url: url.unwrap_or_else(|| self.url.trim().to_owned()),
            key: self.key.trim().to_owned(),
            topics: (!topics.is_empty()).then(|| topics.join(", ")),
            card_minutes: self.card_minutes.filter(|_| self.service == Service::Ntfy),
            ..self
        }
    }

    /// O endereço final de um caminho, que nunca sai do servidor da conta:
    /// - GitHub: API REST ou `/graphql`; no github.com, em api.github.com; no Enterprise, em `/api/v3` e `/api/graphql`;
    /// - GitLab, Kanbanize, openGym e openNutrition: só `/api/…`;
    /// - ntfy: qualquer caminho.
    fn address(&self, path: &str) -> Result<String, RequestError> {
        let base = self.base_url().ok_or(RequestError::Address)?;
        let route = safe_route(path)?;
        let root = match self.service {
            Service::Github if matches!(base.as_str(), "https://github.com" | "https://www.github.com" | "http://github.com" | "http://www.github.com") => {
                "https://api.github.com".to_owned()
            }
            Service::Github if route == "/graphql" => format!("{base}/api"),
            Service::Github => format!("{base}/api/v3"),
            Service::Gitlab | Service::Kanbanize | Service::OpenGym | Service::OpenNutrition if !route.starts_with("/api/") => return Err(RequestError::Path),
            _ => base,
        };
        let origin = |text: &str| Url::parse(text).map(|url| url.origin());
        let address = format!("{root}{path}");
        match (origin(&address), origin(&root)) {
            (Ok(a), Ok(b)) if a == b => Ok(address),
            _ => Err(RequestError::Path),
        }
    }

    /// Só GET e POST; dos cabeçalhos do widget, só os permitidos. A chave entra aqui.
    pub fn request(&self, method: &str, path: &str, headers: &[(String, String)], body: Option<&str>) -> Result<Request, RequestError> {
        let method = method.to_uppercase();
        if method != "GET" && method != "POST" {
            return Err(RequestError::Method);
        }
        if body.is_some_and(|body| body.len() > MAX_BODY) {
            return Err(RequestError::Body);
        }
        let mut request = Request { method, url: self.address(path)?, ..Request::default() };
        let allowed = headers.iter().filter(|(name, _)| ALLOWED_HEADERS.contains(&name.to_lowercase().as_str()));
        request.headers = allowed.cloned().collect();
        if !request.headers.iter().any(|(name, _)| name.eq_ignore_ascii_case("accept")) {
            let accept = if self.service == Service::Github { "application/vnd.github+json" } else { "application/json" };
            request = request.header("Accept", accept);
        }
        let key = self.key.trim();
        if !key.is_empty() {
            let (name, value) = self.service.key_header(key);
            request = request.header(name, &value);
        }
        if request.method == "POST" {
            request.body = body.unwrap_or_default().into();
        }
        Ok(request)
    }
}

/// O caminho sem a query, se for seguro.
fn safe_route(path: &str) -> Result<&str, RequestError> {
    let route = path.split('?').next().unwrap_or_default();
    let decoded = percent_decode_str(route).decode_utf8_lossy();
    let relative = path.starts_with('/') && path.len() <= MAX_PATH;
    let escapes = ["..", "//", "\\", "@", "#"].iter().any(|bad| decoded.contains(bad));
    let broken = path.chars().any(|c| c.is_control() || c == ' ');
    if relative && !escapes && !broken { Ok(route) } else { Err(RequestError::Path) }
}

/// Endereço de cada conta, por id, para os widgets montarem links. A chave nunca sai do app.
pub fn web_links(accounts: &[Account]) -> BTreeMap<String, String> {
    accounts.iter().filter_map(|account| Some((account.id.clone(), account.base_url()?))).collect()
}

fn exposed(response: &Response) -> Map<String, Value> {
    let headers = response.headers.iter().map(|(name, value)| (name.to_lowercase(), value));
    headers.filter(|(name, _)| EXPOSED_HEADERS.contains(&name.as_str())).map(|(name, value)| (name, json!(value))).collect()
}

/// Atende `deskweb.fetch(conta, caminho, init)`: `{ status, body, headers }` ou `{ error, message }`.
pub fn fetch(http: &dyn Http, account: Option<&Account>, call: &Value) -> Value {
    let failure = |code: &str, message: &str| json!({ "error": code, "message": message });
    let Some(account) = account else { return failure("account-missing", "a conta escolhida não existe mais") };
    let headers = call["headers"].as_object().into_iter().flatten();
    let headers: Vec<_> = headers.filter_map(|(name, value)| Some((name.clone(), value.as_str()?.to_owned()))).collect();
    let (method, path) = (call["method"].as_str().unwrap_or("GET"), call["path"].as_str().unwrap_or_default());
    let request = match account.request(method, path, &headers, call["body"].as_str()) {
        Ok(request) => request,
        Err(error) => {
            let (code, message) = error.describe();
            return failure(code, message);
        }
    };
    match http.send(&request) {
        Ok(response) if response.body.len() > MAX_RESPONSE => failure("too-large", "resposta maior que 5 MB"),
        Ok(response) => json!({ "status": response.status, "body": String::from_utf8_lossy(&response.body), "headers": exposed(&response) }),
        Err(FetchError::Offline) => failure("network", "sem conexão com o serviço"),
        Err(FetchError::Timeout) => failure("network", "o serviço demorou demais"),
        Err(_) => failure("network", "sem resposta"),
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TestError {
    Address,
    Fetch(FetchError),
    /// A chave é válida, mas o usuário não tem permissão de API (Kanbanize).
    NoApiAccess,
    Status(u16),
}

/// O Kanbanize responde 401 com este código quando a chave é válida, mas o usuário não tem permissão de API.
fn lacks_api_access(body: &[u8]) -> bool {
    serde_json::from_slice::<Value>(body).is_ok_and(|v| v["error"]["code"] == "A000")
}

/// Botão Testar: devolve quem é o dono da chave, se o serviço disser.
pub fn test(http: &dyn Http, account: &Account) -> Result<Option<String>, TestError> {
    let request = account.request("GET", account.service.test_path(), &[], None).map_err(|_| TestError::Address)?;
    let response = http.send(&request).map_err(TestError::Fetch)?;
    match response.status {
        200..300 => Ok(identity(&response.body)),
        401 | 403 if lacks_api_access(&response.body) => Err(TestError::NoApiAccess),
        status => Err(TestError::Status(status)),
    }
}

fn identity(body: &[u8]) -> Option<String> {
    let body: Value = serde_json::from_slice(body).ok()?;
    let names = ["login", "username", "realname", "name", "email"];
    // "*" é o anônimo do ntfy.
    let found = [&body, &body["data"]].into_iter().flat_map(|source| names.map(|name| source[name].as_str()));
    found.flatten().find(|name| !name.is_empty() && *name != "*").map(str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    pub fn account(service: Service, url: &str, key: &str) -> Account {
        Account { id: "a".into(), service, name: String::new(), url: url.into(), key: key.into(), topics: None, card_minutes: None }
    }

    fn header<'a>(request: &'a Request, name: &str) -> Option<&'a str> {
        request.headers.iter().find(|(n, _)| n.eq_ignore_ascii_case(name)).map(|(_, value)| value.as_str())
    }

    fn url(service: Service, base: &str, path: &str) -> Result<String, RequestError> {
        account(service, base, "").request("GET", path, &[], None).map(|r| r.url)
    }

    struct Answer(Mutex<Vec<Request>>, Result<Response, FetchError>);

    impl Http for Answer {
        fn send(&self, request: &Request) -> Result<Response, FetchError> {
            self.0.lock().unwrap().push(request.clone());
            self.1.clone()
        }
    }

    #[test]
    fn each_service_has_its_api() {
        use Service::*;
        let ok = |text: &str| Ok(text.to_owned());
        assert_eq!(url(Github, "https://github.com/", "/user"), ok("https://api.github.com/user"));
        assert_eq!(url(Github, "https://git.empresa.com", "/user?x=1"), ok("https://git.empresa.com/api/v3/user?x=1"));
        assert_eq!(url(Github, "https://git.empresa.com", "/graphql"), ok("https://git.empresa.com/api/graphql"));
        assert_eq!(url(Gitlab, "https://gitlab.com", "/api/v4/user"), ok("https://gitlab.com/api/v4/user"));
        assert_eq!(url(Gitlab, "https://gitlab.com", "/admin"), Err(RequestError::Path));
        assert_eq!(url(Kanbanize, "http://localhost:3000/kb", "/api/v2/me"), ok("http://localhost:3000/kb/api/v2/me"));
        for service in [OpenGym, OpenNutrition] {
            assert_eq!(url(service, "http://192.168.0.10:8080/", service.test_path()), ok(&format!("http://192.168.0.10:8080{}", service.test_path())));
            assert_eq!(url(service, "http://192.168.0.10:8080", "/"), Err(RequestError::Path));
        }
        assert_eq!(serde_json::to_value([OpenGym, OpenNutrition]).unwrap(), serde_json::json!(["opengym", "opennutrition"]));
        assert_eq!(url(Ntfy, "https://ntfy.sh", "/a,b/json"), ok("https://ntfy.sh/a,b/json"));
        for bad in ["", "github.com", "ftp://a.com", "https://a.com?x=1", "https://u:p@a.com"] {
            assert_eq!(url(Ntfy, bad, "/x"), Err(RequestError::Address), "{bad}");
        }
    }

    #[test]
    fn the_path_cannot_leave_the_server() {
        for bad in ["user", "//evil.com", "/api/../x", "/api/%2e%2e/x", "/api/%2Fx/%2F/y@b", "/api/x#y", "/api/a b", "/api/\\evil", "/api//x", "/api/a\nb"] {
            assert_eq!(url(Service::Gitlab, "https://gitlab.com", bad), Err(RequestError::Path), "{bad}");
        }
        assert_eq!(url(Service::Ntfy, "https://ntfy.sh", &format!("/{}", "a".repeat(MAX_PATH))), Err(RequestError::Path));
    }

    #[test]
    fn the_key_is_added_and_cannot_be_replaced() {
        let headers = [("Authorization".into(), "minha".into()), ("Content-Type".into(), "application/json".into())];
        let request = account(Service::Github, "https://github.com", " chave ").request("post", "/graphql", &headers, Some("{}")).unwrap();
        assert_eq!((request.method.as_str(), request.body.as_slice()), ("POST", b"{}".as_slice()));
        assert_eq!(header(&request, "authorization"), Some("Bearer chave"));
        assert_eq!(header(&request, "content-type"), Some("application/json"));
        assert_eq!(header(&request, "accept"), Some("application/vnd.github+json"));
        let sent = |service, key| account(service, "https://a.com", key).request("GET", "/api/x", &[], None).unwrap();
        assert_eq!(header(&sent(Service::Kanbanize, "k"), "apikey"), Some("k"));
        assert_eq!(header(&sent(Service::Ntfy, "u:p"), "Authorization"), Some("Basic dTpw"));
        assert_eq!(header(&sent(Service::Ntfy, ""), "Authorization"), None);
        let account = account(Service::Github, "https://github.com", "");
        assert_eq!(account.request("DELETE", "/x", &[], None), Err(RequestError::Method));
        assert_eq!(account.request("POST", "/x", &[], Some(&"a".repeat(MAX_BODY + 1))), Err(RequestError::Body));
    }

    #[test]
    fn answers_a_widget() {
        let headers = [("Link", "x"), ("Set-Cookie", "y")].map(|(n, v)| (n.to_owned(), v.to_owned())).to_vec();
        let http = Answer(Mutex::default(), Ok(Response { status: 404, headers, body: b"nada".to_vec() }));
        let account = account(Service::Gitlab, "https://gitlab.com", "k");
        let call = json!({ "path": "/api/v4/x", "headers": { "apikey": "z" } });
        assert_eq!(fetch(&http, Some(&account), &call), json!({ "status": 404, "body": "nada", "headers": { "link": "x" } }));
        assert_eq!(fetch(&http, None, &call)["error"], "account-missing");
        assert_eq!(fetch(&http, Some(&account), &json!({ "path": "/x" }))["error"], "path");
        assert_eq!(http.0.lock().unwrap().len(), 1);
        assert_eq!(fetch(&Answer(Mutex::default(), Err(FetchError::Offline)), Some(&account), &call)["error"], "network");
    }

    #[test]
    fn tests_a_key() {
        let answer = |status, body: &str| Answer(Mutex::default(), Ok(Response { status, body: body.into(), ..Response::default() }));
        let account = account(Service::Kanbanize, "https://a.kanbanize.com", "k");
        assert_eq!(test(&answer(200, r#"{"data":{"username":"ana"}}"#), &account), Ok(Some("ana".into())));
        assert_eq!(test(&answer(200, r#"{"username":"*"}"#), &account), Ok(None));
        assert_eq!(test(&answer(401, ""), &account), Err(TestError::Status(401)));
        assert_eq!(test(&answer(401, r#"{"error":{"code":"A001"}}"#), &account), Err(TestError::Status(401)));
        assert_eq!(test(&answer(401, r#"{"error":{"code":"A000"}}"#), &account), Err(TestError::NoApiAccess));
    }

    #[test]
    fn is_stored_clean() {
        let mut ntfy = account(Service::Ntfy, " https://ntfy.sh/ ", " tk_1234 ");
        ntfy.topics = Some("a,, b  a ç".into());
        let ntfy = ntfy.normalized();
        assert_eq!((ntfy.name.as_str(), ntfy.url.as_str(), ntfy.topics.as_deref()), ("ntfy · ntfy.sh", "https://ntfy.sh", Some("a, b")));
        assert_eq!((ntfy.masked_key().as_str(), ntfy.card_ttl()), ("••••1234", Some(3600.0)));
        assert_eq!(Account { card_minutes: Some(0), ..ntfy.clone() }.card_ttl(), None);
        assert_eq!(web_links(&[ntfy, account(Service::Github, "x", "")]).len(), 1);
    }
}
