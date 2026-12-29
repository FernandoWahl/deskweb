//! "Avisos na mesa": cards mandados por script, n8n, CI ou por um agente pelo MCP (Inbox.swift).

use crate::agents::Millis;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use url::Url;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Level {
    #[default]
    Info,
    #[serde(alias = "sucesso", alias = "success")]
    Ok,
    #[serde(alias = "alerta", alias = "aviso")]
    Warning,
    #[serde(alias = "erro")]
    Error,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Card {
    pub id: String,
    pub title: String,
    pub text: Option<String>,
    pub level: Level,
    /// Quem mandou ("n8n · Deploy", "backup.ps1").
    pub source: Option<String>,
    pub icon: Option<String>,
    pub created: Millis,
    pub updated: Millis,
    /// Quando some sozinho.
    pub expires: Option<Millis>,
    pub url: Option<String>,
    /// Respostas que a pessoa pode dar clicando no card.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub buttons: Vec<String>,
    /// O botão em que a pessoa clicou.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub answer: Option<String>,
    /// Andamento, de 0 a 100.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub progress: Option<f64>,
}

/// O que chega em `POST /v1/cards` ou em `post_card` do MCP.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct CardInput {
    pub id: Option<String>,
    pub title: String,
    pub text: Option<String>,
    pub level: Level,
    pub source: Option<String>,
    pub icon: Option<String>,
    /// Segundos até sumir.
    pub ttl: Option<f64>,
    pub url: Option<String>,
    /// Como o texto, valem até a próxima atualização do card.
    pub buttons: Vec<String>,
    pub progress: Option<f64>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CardError {
    NotJson,
    MissingTitle,
    BadLevel(String),
}

/// Só links que o navegador, o e-mail ou o telefone abrem.
pub fn safe_link(text: &str) -> Option<Url> {
    let url = Url::parse(text.trim()).ok().filter(|_| text.len() <= 4096)?;
    ["http", "https", "mailto", "tel"].contains(&url.scheme()).then_some(url)
}

impl CardInput {
    pub fn parse(json: &Value) -> Result<Self, CardError> {
        if !json.is_object() {
            return Err(CardError::NotJson);
        }
        let text = |key: &str, limit: usize| json[key].as_str().map(|t| t.chars().take(limit).collect::<String>());
        let title = json["title"].as_str().map(str::trim).filter(|t| !t.is_empty()).ok_or(CardError::MissingTitle)?;
        let level = match json["level"].as_str() {
            Some(name) => serde_json::from_value(json["level"].clone()).map_err(|_| CardError::BadLevel(name.into()))?,
            None => Level::Info,
        };
        let mut buttons: Vec<String> = Vec::new();
        for label in json["buttons"].as_array().into_iter().flatten().filter_map(Value::as_str) {
            let label: String = label.trim().chars().take(40).collect();
            if !label.is_empty() && !buttons.contains(&label) {
                buttons.push(label);
            }
        }
        buttons.truncate(4);
        Ok(Self {
            id: text("id", 80).filter(|id| !id.is_empty()),
            title: title.chars().take(120).collect(),
            text: text("text", 500),
            level,
            source: text("source", 60),
            icon: text("icon", 60),
            ttl: json["ttl"].as_f64().or(json["ttl_seconds"].as_f64()).filter(|t| *t > 0.0),
            url: json["url"].as_str().and_then(safe_link).map(String::from),
            buttons,
            progress: json["progress"].as_f64().map(|p| p.clamp(0.0, 100.0)),
        })
    }
}

/// O mesmo id atualiza o card.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Inbox {
    cards: Vec<Card>,
}

impl Inbox {
    /// Passando disso, os mais antigos saem.
    const LIMIT: usize = 50;

    pub fn upsert(&mut self, input: CardInput, now: Millis) -> Card {
        let id = input.id.unwrap_or_else(|| {
            let mut bytes = [0u8; 4];
            getrandom::fill(&mut bytes).expect("o sistema não deu números aleatórios");
            format!("card-{:08x}", u32::from_ne_bytes(bytes))
        });
        let before = self.cards.iter().position(|c| c.id == id).map(|index| self.cards.remove(index));
        let created = before.as_ref().map_or(now, |c| c.created);
        // Atualizar sem estes campos mantém os de antes.
        let (source, icon, url) = before.map(|c| (c.source, c.icon, c.url)).unwrap_or_default();
        let card = Card {
            id,
            title: input.title,
            text: input.text,
            level: input.level,
            source: input.source.or(source),
            icon: input.icon.or(icon),
            created,
            updated: now,
            expires: input.ttl.map(|ttl| now + ttl * 1000.0),
            url: input.url.or(url),
            buttons: input.buttons,
            answer: None,
            progress: input.progress,
        };
        self.cards.push(card.clone());
        self.cards.drain(..self.cards.len().saturating_sub(Self::LIMIT));
        card
    }

    /// A pessoa clicou num botão do card. Respondido, ele some em 10 minutos, tempo de o agente ler. Devolve se o card tinha
    /// esse botão e ainda esperava a resposta.
    pub fn answer(&mut self, id: &str, answer: &str, now: Millis) -> bool {
        const KEPT: Millis = 600_000.0;
        let waiting = |c: &&mut Card| c.id == id && c.answer.is_none() && c.buttons.iter().any(|b| b == answer);
        let Some(card) = self.cards.iter_mut().find(waiting) else { return false };
        card.answer = Some(answer.to_owned());
        card.expires = Some(card.expires.map_or(now + KEPT, |time| time.min(now + KEPT)));
        true
    }

    /// Estes três devolvem se algo mudou.
    pub fn remove(&mut self, id: &str) -> bool {
        self.keep(|card| card.id != id)
    }

    pub fn clear(&mut self) -> bool {
        self.keep(|_| false)
    }

    pub fn expire(&mut self, now: Millis) -> bool {
        self.keep(|card| card.expires.is_none_or(|time| time > now))
    }

    fn keep(&mut self, wanted: impl Fn(&Card) -> bool) -> bool {
        let before = self.cards.len();
        self.cards.retain(wanted);
        self.cards.len() != before
    }

    /// Mais recentes primeiro.
    pub fn sorted(&self) -> Vec<Card> {
        let mut cards = self.cards.clone();
        cards.sort_by(|a, b| b.updated.total_cmp(&a.updated));
        cards
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn reads_levels_in_portuguese_and_refuses_what_is_wrong() {
        let input = CardInput::parse(&json!({ "title": " Backup ", "level": "alerta", "ttl": 60, "id": "b", "url": "javascript:alert(1)" }));
        let expected = CardInput { id: Some("b".into()), title: "Backup".into(), level: Level::Warning, ttl: Some(60.0), ..CardInput::default() };
        assert_eq!(input, Ok(expected));
        assert_eq!(CardInput::parse(&json!({ "title": " " })), Err(CardError::MissingTitle));
        assert_eq!(CardInput::parse(&json!({ "title": "x", "level": "roxo" })), Err(CardError::BadLevel("roxo".into())));
        assert_eq!(CardInput::parse(&json!([])), Err(CardError::NotJson));
    }

    fn input(id: Option<&str>, title: &str) -> CardInput {
        CardInput { id: id.map(str::to_owned), title: title.into(), ..CardInput::default() }
    }

    #[test]
    fn the_same_id_updates_the_card() {
        let mut inbox = Inbox::default();
        inbox.upsert(CardInput { source: Some("ci".into()), ..input(Some("deploy"), "Rodando") }, 0.0);
        inbox.upsert(input(None, "Outro"), 1.0);
        let card = inbox.upsert(input(Some("deploy"), "Terminou"), 2.0);
        assert_eq!((card.source.as_deref(), card.created, card.updated), (Some("ci"), 0.0, 2.0));
        assert_eq!(inbox.sorted().iter().map(|c| c.title.as_str()).collect::<Vec<_>>(), ["Terminou", "Outro"]);
        assert!(inbox.remove("deploy") && !inbox.remove("deploy"));
    }

    #[test]
    fn asks_and_takes_one_answer() {
        let mut inbox = Inbox::default();
        let asked = CardInput::parse(&json!({ "id": "q", "title": "Publicar?", "buttons": ["Sim", " Não ", "Sim", "", 3], "progress": 140 })).unwrap();
        assert_eq!((asked.buttons.as_slice(), asked.progress), (["Sim".to_owned(), "Não".to_owned()].as_slice(), Some(100.0)));
        inbox.upsert(asked, 0.0);
        assert!(!inbox.answer("q", "Talvez", 1.0), "só vale o que o card oferece");
        assert!(inbox.answer("q", "Não", 1.0) && !inbox.answer("q", "Sim", 2.0), "a primeira resposta vale");
        assert_eq!((inbox.cards[0].answer.as_deref(), inbox.cards[0].expires), (Some("Não"), Some(600_001.0)));
        assert_eq!(inbox.upsert(input(Some("q"), "Só aviso"), 3.0).answer, None);
    }

    #[test]
    fn expires_and_keeps_a_limit() {
        let mut inbox = Inbox::default();
        inbox.upsert(CardInput { ttl: Some(10.0), ..input(None, "Some") }, 0.0);
        inbox.upsert(input(None, "Fica"), 0.0);
        assert!(!inbox.expire(9_000.0));
        assert!(inbox.expire(10_000.0));
        assert_eq!(inbox.cards[0].title, "Fica");
        (0..60).for_each(|i| _ = inbox.upsert(input(None, &format!("c{i}")), 0.0));
        assert_eq!((inbox.cards.len(), inbox.cards[49].title.as_str()), (50, "c59"));
        assert!(inbox.clear() && !inbox.clear());
    }
}
