//! Uso da placa de vídeo pelos contadores de desempenho do Windows, os mesmos do Gerenciador de Tarefas.

use deskweb_core::metrics::busiest_engine;
use std::sync::Mutex;
use windows::Win32::System::Performance::{
    PDH_CSTATUS_NEW_DATA, PDH_CSTATUS_VALID_DATA, PDH_FMT_COUNTERVALUE_ITEM_W, PDH_FMT_DOUBLE, PDH_HCOUNTER, PDH_HQUERY,
    PDH_MORE_DATA, PdhAddEnglishCounterW, PdhCollectQueryData, PdhGetFormattedCounterArrayW, PdhOpenQueryW,
};
use windows::core::{PCWSTR, w};

struct Query {
    query: PDH_HQUERY,
    counter: PDH_HCOUNTER,
}

// Os identificadores valem em qualquer thread; o `Mutex` impede duas leituras juntas.
unsafe impl Send for Query {}

/// Fica aberta: o uso é a diferença entre duas leituras.
static QUERY: Mutex<Option<Query>> = Mutex::new(None);

pub fn usage() -> Option<f64> {
    let mut query = QUERY.lock().unwrap();
    if query.is_none() {
        *query = open();
    }
    let Query { query, counter } = query.as_ref()?;
    unsafe {
        if PdhCollectQueryData(*query) != 0 {
            return None;
        }
        let (mut size, mut count) = (0, 0);
        if PdhGetFormattedCounterArrayW(*counter, PDH_FMT_DOUBLE, &mut size, &mut count, None) != PDH_MORE_DATA {
            return None; // primeira leitura, ou computador sem placa de vídeo
        }
        // Os nomes vêm no fim da mesma memória; em itens inteiros, para ela ficar alinhada.
        let mut items = vec![PDH_FMT_COUNTERVALUE_ITEM_W::default(); (size as usize).div_ceil(size_of::<PDH_FMT_COUNTERVALUE_ITEM_W>())];
        if PdhGetFormattedCounterArrayW(*counter, PDH_FMT_DOUBLE, &mut size, &mut count, Some(items.as_mut_ptr())) != 0 {
            return None;
        }
        let valid = items[..count as usize].iter().filter(|item| {
            matches!(item.FmtValue.CStatus, PDH_CSTATUS_VALID_DATA | PDH_CSTATUS_NEW_DATA)
        });
        busiest_engine(valid.filter_map(|item| Some((item.szName.to_string().ok()?, item.FmtValue.Anonymous.doubleValue))))
    }
}

fn open() -> Option<Query> {
    let (mut query, mut counter) = (PDH_HQUERY::default(), PDH_HCOUNTER::default());
    unsafe {
        if PdhOpenQueryW(PCWSTR::null(), 0, &mut query) != 0 {
            return None;
        }
        let path = w!("\\GPU Engine(*)\\Utilization Percentage");
        (PdhAddEnglishCounterW(query, path, 0, &mut counter) == 0).then_some(Query { query, counter })
    }
}
