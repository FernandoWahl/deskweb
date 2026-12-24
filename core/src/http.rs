use std::time::Duration;

const TIMEOUT: Duration = Duration::from_secs(20);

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

/// Aceita só 2xx.
pub fn check_status(status: u16) -> Result<(), FetchError> {
    match status {
        200..=299 => Ok(()),
        429 => Err(FetchError::RateLimited),
        _ => Err(FetchError::Unavailable),
    }
}

pub struct Client(ureq::Agent);

impl Default for Client {
    fn default() -> Self {
        let tls = ureq::tls::TlsConfig::builder()
            .provider(ureq::tls::TlsProvider::NativeTls)
            .root_certs(ureq::tls::RootCerts::PlatformVerifier)
            .build();
        let config = ureq::Agent::config_builder()
            .tls_config(tls)
            .timeout_global(Some(TIMEOUT))
            .http_status_as_error(false)
            .https_only(true)
            .user_agent("DeskWeb")
            .build();
        Self(config.into())
    }
}

impl Http for Client {
    fn send(&self, request: &Request) -> Result<Response, FetchError> {
        let mut builder = ureq::http::Request::builder().method(request.method.as_str()).uri(&request.url);
        for (name, value) in &request.headers {
            builder = builder.header(name, value);
        }
        let request = builder.body(request.body.as_slice()).map_err(|_| FetchError::Unavailable)?;
        let mut response = self.0.run(request).map_err(classify)?;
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
