use std::io::Read;
use std::time::Duration;

const TIMEOUT: Duration = Duration::from_secs(20);
/// Numa resposta que não termina. O ntfy dá sinal a cada 45 s.
const SILENCE: Duration = Duration::from_secs(120);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FetchError {
    /// Sem conexão ou nome não resolvido.
    Offline,
    Timeout,
    /// HTTP 429. A cota da Open-Meteo é por IP: VPN e rede de empresa dividem a mesma.
    RateLimited,
    Unavailable,
    InvalidResponse,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Request {
    pub method: String,
    pub url: String,
    pub headers: Vec<(String, String)>,
    pub body: Vec<u8>,
}

impl Request {
    pub fn get(url: impl Into<String>) -> Self {
        Self { method: "GET".into(), url: url.into(), ..Self::default() }
    }

    pub fn header(mut self, name: &str, value: &str) -> Self {
        self.headers.push((name.into(), value.into()));
        self
    }
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Response {
    pub status: u16,
    pub headers: Vec<(String, String)>,
    pub body: Vec<u8>,
}

impl Response {
    /// O corpo de uma resposta 2xx.
    pub fn success(self) -> Result<Vec<u8>, FetchError> {
        check_status(self.status).map(|()| self.body)
    }
}

pub trait Http: Send + Sync {
    /// Qualquer código HTTP é resposta; erro é não ter resposta.
    fn send(&self, request: &Request) -> Result<Response, FetchError>;

    /// Corpo de uma resposta 2xx.
    fn get(&self, url: &str) -> Result<Vec<u8>, FetchError> {
        self.send(&Request::get(url))?.success()
    }
}

/// Resposta lida aos poucos, enquanto chega.
pub trait Stream: Send + Sync {
    fn open(&self, request: &Request) -> Result<(u16, Box<dyn Read + Send>), FetchError>;
}

/// Aceita só 2xx.
pub fn check_status(status: u16) -> Result<(), FetchError> {
    match status {
        200..=299 => Ok(()),
        429 => Err(FetchError::RateLimited),
        _ => Err(FetchError::Unavailable),
    }
}

type Builder = ureq::config::ConfigBuilder<ureq::typestate::AgentScope>;

pub struct Client(ureq::Agent);

impl Default for Client {
    fn default() -> Self {
        Self::new(true, |config| config.timeout_global(Some(TIMEOUT)))
    }
}

impl Client {
    /// Endereços da pessoa: aceita http, para servidores na rede dela.
    pub fn for_accounts() -> Self {
        Self::new(false, |config| config.timeout_global(Some(TIMEOUT)))
    }

    pub fn for_streams() -> Self {
        Self::new(false, |config| config.timeout_connect(Some(TIMEOUT)).timeout_recv_response(Some(TIMEOUT)).timeout_per_read(Some(SILENCE)))
    }

    fn new(https_only: bool, limit: impl FnOnce(Builder) -> Builder) -> Self {
        let tls = ureq::tls::TlsConfig::builder()
            .provider(ureq::tls::TlsProvider::NativeTls)
            .root_certs(ureq::tls::RootCerts::PlatformVerifier)
            .build();
        let config = ureq::Agent::config_builder()
            .tls_config(tls)
            .http_status_as_error(false)
            .https_only(https_only)
            .user_agent("DeskWeb");
        Self(limit(config).build().into())
    }

    fn run(&self, request: &Request) -> Result<ureq::http::Response<ureq::Body>, FetchError> {
        let mut builder = ureq::http::Request::builder().method(request.method.as_str()).uri(&request.url);
        for (name, value) in &request.headers {
            builder = builder.header(name, value);
        }
        let request = builder.body(request.body.as_slice()).map_err(|_| FetchError::Unavailable)?;
        self.0.run(request).map_err(classify)
    }
}

impl Stream for Client {
    fn open(&self, request: &Request) -> Result<(u16, Box<dyn Read + Send>), FetchError> {
        let response = self.run(request)?;
        Ok((response.status().as_u16(), Box::new(response.into_body().into_reader())))
    }
}

impl Http for Client {
    fn send(&self, request: &Request) -> Result<Response, FetchError> {
        let mut response = self.run(request)?;
        let headers = response.headers().iter();
        let headers = headers.filter_map(|(n, v)| Some((n.to_string(), v.to_str().ok()?.to_owned()))).collect();
        let body = response.body_mut().read_to_vec().map_err(classify)?;
        Ok(Response { status: response.status().as_u16(), headers, body })
    }
}

fn classify(error: ureq::Error) -> FetchError {
    match error {
        ureq::Error::Timeout(_) => FetchError::Timeout,
        ureq::Error::HostNotFound | ureq::Error::ConnectionFailed | ureq::Error::Io(_) => FetchError::Offline,
        _ => FetchError::Unavailable,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_success_is_accepted() {
        assert_eq!(check_status(200), Ok(()));
        assert_eq!(check_status(429), Err(FetchError::RateLimited));
        assert_eq!(check_status(302), Err(FetchError::Unavailable));
        assert_eq!(check_status(500), Err(FetchError::Unavailable));
    }

    /// Precisa de rede: `cargo test -p deskweb-core -- --ignored`.
    #[test]
    #[ignore]
    fn reads_the_real_open_meteo() {
        let client = Client::default();
        let body = client.get(&crate::open_meteo::url(-23.55, -46.63)).unwrap();
        let weather = crate::open_meteo::parse(&body).unwrap();
        assert_eq!(weather.hourly.unwrap().len(), 168);
        assert_eq!(weather.daily.unwrap().len(), 7);
        let cities = crate::cities::parse(&client.get(&crate::cities::url("Curitiba", "pt")).unwrap()).unwrap();
        assert_eq!(cities[0].name, "Curitiba");
    }
}
