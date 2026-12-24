//! "Tocando agora": acompanha a mídia numa thread própria e leva às páginas. Desligado por padrão, porque é pessoal.

use crate::engine::Engine;
use crate::log::Log;
use crate::native::media;
use deskweb_core::now_playing::Command;
use std::sync::Arc;
use std::time::Duration;

/// Entre as conferidas com a função desligada, e depois de uma falha.
const IDLE: Duration = Duration::from_secs(2);
const RETRY: Duration = Duration::from_secs(30);

pub fn watch(engine: Arc<Engine>, log: Arc<Log>) {
    std::thread::spawn(move || {
        let mut watcher = None;
        loop {
            if !engine.wants_now_playing() {
                watcher = None;
                engine.set_now_playing(Ok(None));
                std::thread::sleep(IDLE);
                continue;
            }
            let read = match &mut watcher {
                Some(watcher) => media::Watcher::read(watcher),
                None => media::Watcher::new().and_then(|mut new| {
                    let first = new.read();
                    watcher = Some(new);
                    first
                }),
            };
            match read {
                Ok(playing) => {
                    engine.set_now_playing(Ok(playing));
                    if let Some(watcher) = &watcher {
                        watcher.wait();
                    }
                }
                Err(error) => {
                    log.write(&format!("tocando agora indisponível: {error}"));
                    engine.set_now_playing(Err(error.to_string()));
                    watcher = None;
                    std::thread::sleep(RETRY);
                }
            }
        }
    });
}

/// Numa thread própria: o app que toca pode demorar a responder.
pub fn send(command: Command, log: Arc<Log>) {
    std::thread::spawn(move || match media::send(command) {
        Ok(true) => {}
        Ok(false) => log.write(&format!("o app que está tocando não aceitou {command:?}")),
        Err(error) => log.write(&format!("mídia: {command:?}: {error}")),
    });
}
