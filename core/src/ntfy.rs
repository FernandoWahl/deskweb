//! Mensagem do ntfy (https://ntfy.sh), que vira card em Avisos na mesa (Ntfy.swift).

use crate::accounts::{Account, RequestError};
use crate::http;
use crate::inbox::{CardInput, Level};
use crate::local_http::Request;
use serde_json::{Value, json};

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Message {
    pub id: Option<String>,
    pub topic: String,
    pub title: Option<String>,
    pub message: Option<String>,
    /// 1 (mínima) a 5 (máxima).
    pub priority: u8,
    pub tags: Vec<String>,
    pub click: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PublishError {
    BadTopic,
    BadPriority(String),
    NotJson,
}

/// Letras, números, `-` e `_`, até 64.
pub fn is_valid_topic(topic: &str) -> bool {
    (1..=64).contains(&topic.len()) && topic.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

/// Tópicos de um texto livre ("alertas, backup ci"): inválidos e repetidos saem.
pub fn topics(text: &str) -> Vec<String> {
    let mut topics: Vec<String> = Vec::new();
    for topic in text.split([',', ' ', '\n', '\t', ';']).filter(|topic| is_valid_topic(topic)) {
        if !topics.iter().any(|known| known == topic) {
            topics.push(topic.to_owned());
        }
    }
    topics
}

/// Assina todos os tópicos da conta numa conexão. `since`: a última mensagem recebida ou um horário Unix, para pedir o
/// que chegou com a conexão caída.
pub fn subscription(account: &Account, since: &str) -> Result<http::Request, RequestError> {
    let topics = account.ntfy_topics();
    if topics.is_empty() {
        return Err(RequestError::Path);
    }
    let since = if is_valid_topic(since) { format!("?since={since}") } else { String::new() };
    let request = account.request("GET", &format!("/{}/json{since}", topics.join(",")), &[], None)?;
    // Compactada, cada linha esperaria a seguinte.
    Ok(request.header("Accept-Encoding", "identity"))
}

fn priority(name: &str) -> Result<u8, PublishError> {
    Ok(match name.trim().to_lowercase().as_str() {
        "1" | "min" => 1,
        "2" | "low" => 2,
        "3" | "default" => 3,
        "4" | "high" => 4,
        "5" | "max" | "urgent" => 5,
        _ => return Err(PublishError::BadPriority(name.into())),
    })
}

impl Message {
    /// Com `topic`, o corpo é o texto e o resto vem nos cabeçalhos ou na query; sem ele, o corpo é o JSON do ntfy.
    pub fn publish(topic: Option<&str>, request: &Request) -> Result<Self, PublishError> {
        let message = match topic {
            Some(topic) => Self::from_fields(topic, request)?,
            None => Self::from_json(&serde_json::from_slice(&request.body).map_err(|_| PublishError::NotJson)?)?,
        };
        // Como no ntfy, uma publicação sem texto vira "triggered".
        let text = message.message.filter(|t| !t.trim().is_empty()).unwrap_or_else(|| "triggered".into());
        Ok(Self { message: Some(text), ..message })
    }

    fn from_fields(topic: &str, request: &Request) -> Result<Self, PublishError> {
        if !is_valid_topic(topic) {
            return Err(PublishError::BadTopic);
        }
        let field = |names: &[&str]| {
            names.iter().find_map(|name| {
                let header = request.header(name).or_else(|| request.header(&format!("x-{name}")));
                header.or_else(|| request.query(name)).filter(|v| !v.is_empty()).map(str::to_owned)
            })
        };
        let body = &request.body[..request.body.len().min(4096)];
        Ok(Self {
            id: None,
            topic: topic.into(),
            title: field(&["title", "ti", "t"]),
            message: field(&["message", "m"]).or_else(|| Some(String::from_utf8_lossy(body).into_owned())),
            priority: field(&["priority", "prio", "p"]).map_or(Ok(3), |p| priority(&p))?,
            tags: field(&["tags", "tag", "ta"]).map(|t| split_tags(&t)).unwrap_or_default(),
            click: field(&["click"]),
        })
    }

    pub fn from_json(json: &Value) -> Result<Self, PublishError> {
        if !json.is_object() {
            return Err(PublishError::NotJson);
        }
        let text = |key: &str| json[key].as_str().map(str::to_owned);
        let topic = text("topic").filter(|t| is_valid_topic(t)).ok_or(PublishError::BadTopic)?;
        let level = match &json["priority"] {
            Value::Null => 3,
            Value::String(name) => priority(name)?,
            other => priority(&other.to_string())?,
        };
        let tags = json["tags"].as_array().into_iter().flatten().filter_map(Value::as_str).map(str::to_owned).collect();
        let message = text("message").map(|m| m.chars().take(4096).collect());
        Ok(Self { id: text("id"), topic, title: text("title"), message, priority: level, tags, click: text("click") })
    }

    /// Uma linha da assinatura. `open` e `keepalive` não são mensagem.
    pub fn from_line(line: &str) -> Option<Self> {
        let event: Value = serde_json::from_str(line).ok()?;
        if event["event"] == "message" { Self::from_json(&event).ok() } else { None }
    }

    /// Uma tag conhecida decide (✅ ok, ⚠️ alerta, 🚨 erro); sem ela, a prioridade.
    fn level(&self) -> Level {
        const TAGS: [(Level, &[&str]); 3] = [
            (Level::Error, &["error", "erro", "x", "rotating_light", "no_entry", "no_entry_sign", "skull", "red_circle", "fire", "boom", "sos"]),
            (Level::Warning, &["warning", "alerta", "aviso", "exclamation", "heavy_exclamation_mark", "bangbang", "triangular_flag_on_post", "yellow_circle"]),
            (Level::Ok, &["ok", "success", "sucesso", "white_check_mark", "heavy_check_mark", "ballot_box_with_check", "tada", "+1", "partying_face", "green_circle"]),
        ];
        let has = |names: &[&str]| self.tags.iter().any(|tag| names.contains(&tag.to_lowercase().as_str()));
        TAGS.iter().find(|(_, names)| has(names)).map_or(
            match self.priority {
                5 => Level::Error,
                4 => Level::Warning,
                _ => Level::Info,
            },
            |(level, _)| *level,
        )
    }

    /// Passa pelas mesmas regras de `POST /v1/cards`: tamanhos e só links seguros.
    pub fn card(&self, ttl: Option<f64>) -> CardInput {
        let title = self.title.as_deref().map(str::trim).filter(|t| !t.is_empty()).unwrap_or(&self.topic);
        let card = json!({
            "title": title,
            "text": self.message.as_deref().map(str::trim).filter(|t| !t.is_empty()),
            "level": self.level(),
            "source": format!("ntfy · {}", self.topic),
            "id": self.id.as_ref().map(|id| format!("ntfy-{id}")),
            "url": self.click,
            "ttl": ttl,
        });
        CardInput::parse(&card).expect("o tópico nunca é vazio")
    }
}

fn split_tags(tags: &str) -> Vec<String> {
    tags.split(',').map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned).collect()
}
