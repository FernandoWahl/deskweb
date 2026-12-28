//! Ajustes › Contas (AccountsPane.swift, AccountsClient.swift, NtfyController.swift): faz as chamadas dos widgets com a
//! chave da conta escolhida e põe na mesa as mensagens dos tópicos do ntfy.

use crate::agents::Agents;
use crate::engine::Engine;
use crate::log::Log;
use crate::texts::t;
use deskweb_core::accounts::{self, Account, TestError};
use deskweb_core::http::{Client, FetchError, Http};
use deskweb_core::local_api::Desk;
use deskweb_core::ntfy_feed::{Feeds, Problem, Status};
use deskweb_core::profiles::new_id;
use serde_json::{Value, json};
use std::sync::Arc;
use tauri::State;

pub struct Accounts {
    engine: Arc<Engine>,
    agents: Arc<Agents>,
    log: Arc<Log>,
    http: Client,
    feeds: Arc<Feeds>,
}

impl Accounts {
    pub fn new(engine: Arc<Engine>, agents: Arc<Agents>, log: Arc<Log>) -> Arc<Self> {
        let desk = Arc::clone(&agents);
        let feeds = Feeds::new(Box::new(Client::for_streams()), Box::new(move |card| _ = desk.post_card(card)));
        let accounts = Arc::new(Self { engine, agents, log, http: Client::for_accounts(), feeds });
        accounts.reload();
        accounts
    }

    /// As contas mudaram: refaz as assinaturas e avisa as páginas.
    pub fn reload(&self) {
        self.feeds.reload(&self.engine.with_settings(|s| s.accounts.clone()));
        self.agents.publish();
    }

    fn find(&self, id: &str) -> Option<Account> {
        self.engine.with_settings(|s| s.accounts.iter().find(|a| a.id == id).cloned())
    }

    /// Atende `deskweb.fetch`. Demora o que o serviço demorar.
    pub fn fetch(&self, call: &Value) -> Value {
        accounts::fetch(&self.http, call["account"].as_str().and_then(|id| self.find(id)).as_ref(), call)
    }

    fn change(&self, edit: impl FnOnce(&mut Vec<Account>)) -> Result<(), String> {
        self.engine.change(|settings| edit(&mut settings.accounts))?;
        self.reload();
        Ok(())
    }

    /// Só do ntfy com tópicos.
    fn feed(&self, id: &str) -> Option<Value> {
        let language = self.engine.language();
        let t = |text| t(&language, text);
        Some(match self.feeds.status(id)? {
            Status::Connecting => json!({ "state": "connecting" }),
            Status::Connected => json!({ "state": "connected" }),
            Status::Failed(problem) => {
                let message = match problem {
                    Problem::Account => t("Endereço ou tópicos inválidos").to_owned(),
                    Problem::Status(401 | 403) => t("O servidor recusou a chave para estes tópicos").to_owned(),
                    Problem::Status(status) => t("O servidor respondeu %lld").replace("%lld", &status.to_string()),
                    Problem::Fetch(error) => describe_fetch(&language, error).to_owned(),
                };
                json!({ "state": "failed", "message": message })
            }
        })
    }
}

fn describe_fetch(language: &str, error: FetchError) -> &'static str {
    match error {
        FetchError::Offline => t(language, "Sem conexão"),
        _ => t(language, "Sem resposta do serviço."),
    }
}

type Shared<'a> = State<'a, Arc<Accounts>>;

/// A chave só vai mascarada; a inteira, por `read_account`, para editar.
#[tauri::command(async)]
pub fn read_accounts(accounts: Shared) -> Vec<Value> {
    let list = accounts.engine.with_settings(|s| s.accounts.iter().map(|a| (a.clone(), s.account_uses(&a.id))).collect::<Vec<_>>());
    let describe = |(account, uses): (Account, usize)| {
        json!({
            "id": account.id, "service": account.service, "name": account.name, "url": account.url, "key": account.masked_key(),
            "topics": account.ntfy_topics(), "uses": uses, "feed": accounts.feed(&account.id),
        })
    };
    list.into_iter().map(describe).collect()
}

#[tauri::command(async)]
pub fn read_account(accounts: Shared, id: &str) -> Option<Account> {
    accounts.find(id)
}

/// Sem id, é uma conta nova.
#[tauri::command(async)]
pub fn save_account(accounts: Shared, account: Account) -> Result<(), String> {
    let mut account = account.normalized();
    if account.base_url().is_none() {
        return Err(t(&accounts.engine.language(), "Endereço inválido. Use https://…").into());
    }
    if account.id.is_empty() {
        account.id = new_id();
    }
    accounts.change(|list| match list.iter_mut().find(|a| a.id == account.id) {
        Some(known) => *known = account,
        None => list.push(account),
    })
}

#[tauri::command(async)]
pub fn remove_account(accounts: Shared, id: &str) -> Result<(), String> {
    accounts.change(|list| list.retain(|a| a.id != id))
}

/// A conta não precisa estar salva. Devolve quem é o dono da chave, se o serviço disser.
#[tauri::command(async)]
pub fn test_account(accounts: Shared, account: Account) -> Result<Option<String>, String> {
    let language = accounts.engine.language();
    let status_text = |text, status: u16| t(&language, text).replace("%lld", &status.to_string());
    accounts::test(&accounts.http as &dyn Http, &account.normalized()).map_err(|error| {
        accounts.log.write(&format!("teste de conta: {error:?}"));
        match error {
            TestError::Address => t(&language, "Endereço inválido. Use https://…").into(),
            TestError::Fetch(error) => describe_fetch(&language, error).into(),
            TestError::NoApiAccess => t(&language, "Sua chave é válida, mas seu usuário não tem acesso à API. Peça a quem administra o serviço.").into(),
            TestError::Status(404) => t(&language, "Endereço não encontrado (HTTP 404). Confira o endereço.").into(),
            TestError::Status(status @ (401 | 403)) => status_text("O serviço recusou a chave (HTTP %lld).", status),
            TestError::Status(status) => status_text("O serviço respondeu HTTP %lld.", status),
        }
    })
}
