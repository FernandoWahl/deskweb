//! Assina os tópicos das contas do ntfy (NtfyController.swift). Uma conexão por conta; quando cai, volta sozinha com espera
//! crescente e pede o que perdeu.

use crate::accounts::Account;
use crate::http::{FetchError, Stream};
use crate::inbox::CardInput;
use crate::ntfy::{Message, subscription};
use crate::time::now;
use std::collections::HashMap;
use std::io::{BufRead, BufReader};
use std::sync::{Arc, Mutex};
use std::time::Duration;

const FIRST_WAIT: Duration = Duration::from_secs(2);
const LONGEST_WAIT: Duration = Duration::from_secs(300);

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Problem {
    /// Endereço ou tópicos.
    Account,
    Status(u16),
    Fetch(FetchError),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Status {
    Connecting,
    Connected,
    Failed(Problem),
}

struct Feed {
    /// Como estava ao abrir: se mudar, abre outra.
    account: Account,
    status: Status,
    /// Separa a conexão atual de uma antiga que ainda não terminou.
    turn: u64,
}

#[derive(Default)]
struct State {
    feeds: HashMap<String, Feed>,
    /// De onde cada conta continua: a última mensagem ou a hora da primeira conexão.
    since: HashMap<String, String>,
    turns: u64,
}

type Deliver = Box<dyn Fn(CardInput) + Send + Sync>;

pub struct Feeds {
    stream: Box<dyn Stream>,
    deliver: Deliver,
    state: Mutex<State>,
}

impl Feeds {
    pub fn new(stream: Box<dyn Stream>, deliver: Deliver) -> Arc<Self> {
        Arc::new(Self { stream, deliver, state: Mutex::default() })
    }

    /// Abre, fecha ou reabre as conexões conforme as contas.
    pub fn reload(self: &Arc<Self>, accounts: &[Account]) {
        let mut state = self.state.lock().unwrap();
        let wanted = |id: &str| accounts.iter().find(|a| a.id == id && !a.ntfy_topics().is_empty() && a.base_url().is_some());
        state.feeds.retain(|id, feed| wanted(id) == Some(&feed.account));
        state.since.retain(|id, _| wanted(id).is_some());
        for account in accounts {
            if wanted(&account.id).is_none() || state.feeds.contains_key(&account.id) {
                continue;
            }
            state.turns += 1;
            let turn = state.turns;
            state.since.entry(account.id.clone()).or_insert_with(|| now().to_string());
            state.feeds.insert(account.id.clone(), Feed { account: account.clone(), status: Status::Connecting, turn });
            let (feeds, account) = (Arc::clone(self), account.clone());
            std::thread::spawn(move || feeds.follow(&account, turn));
        }
    }

    pub fn status(&self, id: &str) -> Option<Status> {
        self.state.lock().unwrap().feeds.get(id).map(|feed| feed.status.clone())
    }

    /// Só a conexão atual muda algo; devolve se ainda é ela.
    fn update(&self, id: &str, turn: u64, change: impl FnOnce(&mut Feed, &mut String)) -> bool {
        let State { feeds, since, .. } = &mut *self.state.lock().unwrap();
        let feed = feeds.get_mut(id).filter(|feed| feed.turn == turn);
        feed.zip(since.get_mut(id)).map(|(feed, since)| change(feed, since)).is_some()
    }

    fn follow(&self, account: &Account, turn: u64) {
        let mut wait = FIRST_WAIT;
        loop {
            let mut since = String::new();
            if !self.update(&account.id, turn, |_, last| since.clone_from(last)) {
                return;
            }
            let status = match self.listen(account, turn, &since) {
                // O servidor fechou ou a rede caiu no meio: tenta de novo.
                Ok(()) => {
                    wait = FIRST_WAIT;
                    Status::Connecting
                }
                Err(problem) => Status::Failed(problem),
            };
            if !self.update(&account.id, turn, |feed, _| feed.status = status) {
                return;
            }
            std::thread::sleep(wait);
            wait = (wait * 2).min(LONGEST_WAIT);
        }
    }

    fn listen(&self, account: &Account, turn: u64, since: &str) -> Result<(), Problem> {
        let request = subscription(account, since).map_err(|_| Problem::Account)?;
        let (status, body) = self.stream.open(&request).map_err(Problem::Fetch)?;
        if status != 200 {
            return Err(Problem::Status(status));
        }
        let mut current = self.update(&account.id, turn, |feed, _| feed.status = Status::Connected);
        for line in BufReader::new(body).lines().map_while(Result::ok) {
            if !current {
                break;
            }
            let Some(message) = Message::from_line(&line) else { continue };
            current = self.update(&account.id, turn, |_, since| message.id.iter().for_each(|id| since.clone_from(id)));
            if current {
                (self.deliver)(message.card(account.card_ttl()));
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::accounts::Service;
    use crate::http::Request;
    use std::io::Read;
    use std::sync::mpsc::{Receiver, Sender, channel};

    /// Cada conexão entrega um texto e fica aberta até o teste acabar.
    struct Server {
        asked: Mutex<Sender<String>>,
        status: u16,
    }

    struct Open(Receiver<()>);

    impl Read for Open {
        fn read(&mut self, _: &mut [u8]) -> std::io::Result<usize> {
            let _ = self.0.recv();
            Ok(0)
        }
    }

    impl Stream for Server {
        fn open(&self, request: &Request) -> Result<(u16, Box<dyn Read + Send>), FetchError> {
            self.asked.lock().unwrap().send(request.url.clone()).unwrap();
            let lines = concat!(
                r#"{"event":"open","topic":"a"}"#, "\n",
                r#"{"event":"message","id":"m1","topic":"a","title":"Backup","message":"falhou","priority":5}"#, "\n",
                r#"{"event":"keepalive","topic":"a"}"#, "\n",
            );
            let (keep, wait) = channel();
            std::mem::forget(keep);
            Ok((self.status, Box::new(lines.as_bytes().chain(Open(wait)))))
        }
    }

    fn account(topics: &str) -> Account {
        let (url, key) = ("https://ntfy.sh".into(), String::new());
        Account { id: "c".into(), service: Service::Ntfy, name: "n".into(), url, key, topics: Some(topics.into()), card_minutes: Some(10) }
    }

    fn feeds(status: u16) -> (Arc<Feeds>, Receiver<String>, Receiver<CardInput>) {
        let ((asked, urls), (sent, cards)) = (channel(), channel());
        let sent = Mutex::new(sent);
        let deliver = Box::new(move |card| sent.lock().unwrap().send(card).unwrap());
        (Feeds::new(Box::new(Server { asked: Mutex::new(asked), status }), deliver), urls, cards)
    }

    const SOON: Duration = Duration::from_secs(5);

    #[test]
    fn delivers_messages_and_continues_from_the_last_one() {
        let (feeds, urls, cards) = feeds(200);
        feeds.reload(&[account("a")]);
        assert!(urls.recv_timeout(SOON).unwrap().starts_with("https://ntfy.sh/a/json?since=1"));
        let card = cards.recv_timeout(SOON).unwrap();
        assert_eq!((card.title.as_str(), card.ttl), ("Backup", Some(600.0)));
        assert_eq!(feeds.status("c"), Some(Status::Connected));
        feeds.reload(&[account("a")]);
        assert!(urls.try_recv().is_err(), "nada mudou: a mesma conexão");
        feeds.reload(&[account("a, b")]);
        assert_eq!(urls.recv_timeout(SOON).unwrap(), "https://ntfy.sh/a,b/json?since=m1");
        feeds.reload(&[account("")]);
        assert_eq!(feeds.status("c"), None);
    }

    #[test]
    fn a_refused_key_shows_up() {
        let (feeds, urls, _cards) = feeds(403);
        feeds.reload(&[account("a")]);
        urls.recv_timeout(SOON).unwrap();
        let limit = std::time::Instant::now() + SOON;
        while feeds.status("c") != Some(Status::Failed(Problem::Status(403))) {
            assert!(std::time::Instant::now() < limit);
            std::thread::sleep(Duration::from_millis(10));
        }
    }
}
