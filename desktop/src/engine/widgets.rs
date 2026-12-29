//! Os widgets nas telas: o que a página desenha e as mudanças que vêm dela, do menu e dos ajustes (WallpaperManager.swift).
//! `profile` nulo é o que vale na tela.

use super::{Carry, Engine, State};
use crate::native;
use crate::texts::t;
use deskweb_core::desk_shortcut::{self, Kind, Tile};
use deskweb_core::local_api::WidgetChange;
use deskweb_core::settings::{Options, Settings};
use deskweb_core::widget_compiler::CompileError;
use deskweb_core::widget_library::{MAC_ONLY, PREFIX};
use deskweb_core::widgets::{Grid, Incoming, Layer, Placement, ScreenWidgets, Size, Sizes, broken};
use serde_json::{Value, json};
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

const FOLLOW_LIBRARY: Duration = Duration::from_secs(3);

/// O que muda numa grade, pela tela Widgets dos ajustes. Nulo volta ao padrão.
#[derive(serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GridChoice {
    rows: Option<i64>,
    cell_min: Option<i64>,
    cell_max: Option<i64>,
    icon_columns: i64,
    icon_rows: Option<i64>,
}

impl Engine {
    /// Lê a biblioteca numa thread própria e percebe os arquivos que a pessoa muda por fora.
    pub(super) fn follow_library(self: &Arc<Self>) {
        let engine = Arc::downgrade(self);
        std::thread::spawn(move || {
            let mut last_error = String::new();
            while let Some(engine) = engine.upgrade() {
                if let Ok(true) = engine.scenes.reload() {
                    engine.log.write(&format!("papéis de parede: {} na pasta", engine.scenes.items().len()));
                    engine.scenes_changed();
                }
                let error = match engine.widgets.reload() {
                    Ok(true) => {
                        engine.log.write(&format!("widgets: {} na biblioteca", engine.widgets.items().len()));
                        engine.notify();
                        String::new()
                    }
                    Ok(false) => String::new(),
                    Err(error) => error.to_string(),
                };
                if !error.is_empty() && error != last_error {
                    engine.log.write(&format!("widgets: pasta não lida: {error}"));
                }
                last_error = error;
                drop(engine);
                std::thread::sleep(FOLLOW_LIBRARY);
            }
        });
    }

    /// Lê a pasta agora e leva às telas, sem esperar a próxima conferida.
    pub fn reload_widgets(&self) -> Result<(), String> {
        self.widgets.reload().map_err(|e| e.to_string())?;
        self.notify();
        Ok(())
    }

    pub fn reload_scenes(&self) -> Result<(), String> {
        self.scenes.reload().map_err(|e| e.to_string())?;
        self.scenes_changed();
        Ok(())
    }

    /// O papel de parede em uso pode ter mudado, e com ele o que buscar.
    fn scenes_changed(&self) {
        self.follow_settings(&mut self.state.lock().unwrap());
        self.notify();
    }

    pub(super) fn has_widgets(&self, settings: &Settings) -> bool {
        self.connected.lock().unwrap().iter().any(|s| !settings.screen_widgets(settings.profile_on(&s.id), &s.id).widgets.is_empty())
    }

    /// Nada numa tela com URL própria, desligada, ou antes de ler a biblioteca.
    pub(super) fn widget_layer(&self, state: &State, settings: &Settings, screen: &str) -> Option<Layer> {
        if settings.pages.url(screen).is_some() || !self.widgets.is_loaded() {
            return None;
        }
        let bounds = *self.areas.lock().unwrap().get(screen)?;
        let widgets = settings.screen_widgets(settings.active_profile(), screen);
        let grid = Grid::new(bounds, &widgets, state.system.desktop_icons);
        let mut items = grid.arrange(&widgets.widgets, &self.widgets.sizes());
        let language = state.settings.formats.resolve(&state.system.format).language;
        let mut layer = Layer { grid, items: Vec::new(), editing: state.editing, definitions: Default::default(), shortcuts: Default::default(), incoming: None };
        layer.incoming = state.carrying.as_ref().filter(|c| c.to == screen).map(|c| Incoming { spot: c.landing.clone() });
        for item in &mut items {
            if let Some(kind) = Kind::of(&item.widget) {
                layer.shortcuts.extend(self.tile(kind, item).map(|tile| (item.id.clone(), json!(tile))));
                continue;
            }
            let widget = self.widgets.find(&item.widget);
            if let Some(Ok(compiled)) = widget.as_ref().map(|w| &w.result) {
                item.options = Some(compiled.manifest.resolve(&item.options.take().unwrap_or_default()));
            }
            layer.definitions.entry(item.widget.clone()).or_insert_with(|| match &widget {
                Some(widget) => match &widget.result {
                    Ok(compiled) => compiled.definition(),
                    Err(error) => broken(widget.title(), &describe(&language, error)),
                },
                None => broken(item.widget.trim_start_matches(PREFIX), t(&language, "Arquivo não encontrado (apagado ou renomeado)")),
            });
        }
        layer.items = items;
        Some(layer)
    }

    fn tile(&self, kind: Kind, item: &Placement) -> Option<Tile> {
        let path = desk_shortcut::path(item)?;
        let missing = !Path::new(path).exists();
        let icon = if missing { None } else { self.icon(path) };
        Some(Tile { kind, name: desk_shortcut::name(path).to_owned(), icon, missing })
    }

    fn icon(&self, path: &str) -> Option<String> {
        self.icons.lock().unwrap().entry(path.to_owned()).or_insert_with(|| native::file_icon(path)).clone()
    }

    /// Grade e widgets da tela como a página os mostra; nada numa tela com URL própria.
    pub fn layout(&self, screen: &str) -> Option<(Grid, Vec<Placement>)> {
        if self.page_url(screen).is_some() {
            return None;
        }
        self.layout_in(screen, None).map(|(_, grid, items)| (grid, items))
    }

    /// O que está guardado, a grade e a disposição nela. Nada com a tela desligada.
    pub fn layout_in(&self, screen: &str, profile: Option<&str>) -> Option<(ScreenWidgets, Grid, Vec<Placement>)> {
        let bounds = *self.areas.lock().unwrap().get(screen)?;
        let (widgets, icons) = {
            let state = self.state.lock().unwrap();
            let profile = profile.unwrap_or(state.settings.profile_on(screen));
            (state.settings.screen_widgets(profile, screen), state.system.desktop_icons)
        };
        let grid = Grid::new(bounds, &widgets, icons);
        let items = grid.arrange(&widgets.widgets, &self.widgets.sizes());
        Some((widgets, grid, items))
    }

    /// Muda e grava os widgets de uma tela. A grade é a de antes da mudança.
    fn edit_screen<T>(&self, screen: &str, profile: Option<&str>, edit: impl FnOnce(&Grid, &mut ScreenWidgets) -> T) -> Result<T, String> {
        let bounds = self.areas.lock().unwrap().get(screen).copied();
        let icons = self.state.lock().unwrap().system.desktop_icons;
        let mut result = None;
        let mut saved = Ok(());
        self.change(|settings| {
            let profile = profile.unwrap_or(settings.profile_on(screen)).to_owned();
            let mut widgets = settings.screen_widgets(&profile, screen);
            let grid = Grid::new(bounds.unwrap_or_default(), &widgets, icons);
            result = Some(edit(&grid, &mut widgets));
            saved = settings.set_screen_widgets(&profile, screen, &widgets);
        })?;
        saved.map_err(|e| e.to_string())?;
        result.ok_or_else(|| "nada mudou".into())
    }

    /// Devolve o id do widget posto, ou nada sem espaço livre.
    pub fn add_widget(&self, widget: &str, screen: &str, profile: Option<&str>) -> Result<Option<String>, String> {
        let Some(Sizes { default, min, .. }) = self.widgets.sizes().get(widget).copied() else { return Ok(None) };
        let spot = self.spot.lock().unwrap().take_if(|(wanted, _)| wanted == screen && profile.is_none()).map(|(_, spot)| spot);
        self.edit_screen(screen, profile, |grid, layer| {
            let (at, size) = grid.place(&[default, min], spot, &layer.widgets)?;
            let item = Placement::new(widget, at, size);
            let id = item.id.clone();
            layer.widgets.push(item);
            Some(id)
        })
    }

    pub fn aim(&self, screen: &str, spot: Option<(i64, i64)>) {
        *self.spot.lock().unwrap() = spot.map(|spot| (screen.to_owned(), spot));
    }

    /// Atalho para um app, uma pasta ou um arquivo. Devolve se havia espaço.
    pub fn add_shortcut(&self, path: &Path, screen: &str, spot: Option<(i64, i64)>) -> Result<bool, String> {
        let text = path.to_str().ok_or("caminho com letras que não dá para guardar")?;
        let kind = Kind::new(text, path.is_dir());
        self.edit_screen(screen, None, |grid, layer| {
            let place = grid.place(&[desk_shortcut::SIZES.default], spot, &layer.widgets);
            layer.widgets.extend(place.map(|(at, _)| desk_shortcut::placement(text, kind, at)));
            place.is_some()
        })
    }

    /// Arquivos soltos na mesa: cada um vira um atalho, a partir do quadro em que caíram.
    pub fn drop_files(&self, paths: &[std::path::PathBuf], screen: &str, (x, y): (f64, f64)) -> bool {
        const LIMIT: usize = 20;
        let Some((grid, _)) = self.layout(screen) else { return false };
        let mut spot = grid.cell_at(x, y);
        let mut added = false;
        for path in paths.iter().take(LIMIT) {
            // Se não gravar, `change` já anota no registro.
            added |= self.add_shortcut(path, screen, spot.take()).unwrap_or(false);
        }
        added
    }

    pub fn remove_widget(&self, instance: &str, screen: &str, profile: Option<&str>) -> Result<(), String> {
        self.edit_screen(screen, profile, |_, layer| layer.widgets.retain(|w| w.id != instance))
    }

    pub fn resize_widget(&self, instance: &str, size: Size, screen: &str) -> Result<(), String> {
        self.edit_screen(screen, None, |grid, layer| {
            let Some(index) = layer.widgets.iter().position(|w| w.id == instance) else { return };
            let changed = Placement { w: size.w, h: size.h, ..layer.widgets[index].clone() };
            if grid.fits(&changed, &layer.widgets) {
                layer.widgets[index] = changed;
            }
        })
    }

    /// O que um agente pediu para mudar num widget da tela. Devolve como ele ficou.
    pub fn change_widget(&self, instance: &str, change: &WidgetChange, screen: &str) -> Result<Placement, String> {
        let sizes = self.widgets.sizes();
        self.edit_screen(screen, None, |grid, layer| {
            let index = layer.widgets.iter().position(|w| w.id == instance);
            let index = index.ok_or_else(|| format!("No widget instance {instance} on this screen"))?;
            let mut item = layer.widgets[index].clone();
            (item.x, item.y) = (change.x.unwrap_or(item.x), change.y.unwrap_or(item.y));
            (item.w, item.h) = (change.w.unwrap_or(item.w), change.h.unwrap_or(item.h));
            if let Some(Sizes { min, max, .. }) = sizes.get(&item.widget)
                && !((min.w..=max.w).contains(&item.w) && (min.h..=max.h).contains(&item.h))
            {
                return Err(format!("This widget goes from {}x{} to {}x{}", min.w, min.h, max.w, max.h));
            }
            if !grid.fits(&item, &layer.widgets) {
                return Err(format!("It does not fit there. The grid has {} columns and {} rows; see the other widgets in get_desk.", grid.columns, grid.rows));
            }
            if !change.options.is_empty() {
                let widget = self.widgets.find(&item.widget);
                let options = widget.iter().filter_map(|w| w.result.as_ref().ok()).flat_map(|c| &c.manifest.options);
                let known: Vec<&str> = options.filter_map(|o| o["key"].as_str()).collect();
                if let Some(wrong) = change.options.keys().find(|key| !known.contains(&key.as_str())) {
                    return Err(format!("No option {wrong}. Options: {}", known.join(", ")));
                }
                item.options.get_or_insert_default().extend(change.options.clone());
            }
            layer.widgets[index] = item.clone();
            Ok(item)
        })?
    }

    /// Com as mesmas opções. Devolve se havia espaço.
    pub fn duplicate_widget(&self, instance: &str, screen: &str) -> Result<bool, String> {
        self.edit_screen(screen, None, |grid, layer| {
            let Some(original) = layer.widgets.iter().find(|w| w.id == instance).cloned() else { return false };
            let place = grid.place(&[original.size()], None, &layer.widgets);
            layer.widgets.extend(place.map(|(at, size)| Placement { options: original.options, ..Placement::new(&original.widget, at, size) }));
            place.is_some()
        })
    }

    /// As outras telas com widgets, pelo id e pelo nome, e se há espaço para este, para o menu "Mover para".
    pub fn move_targets(&self, instance: &str, screen: &str) -> Vec<(String, String, bool)> {
        let Some(item) = self.item(instance, screen) else { return Vec::new() };
        let others = self.connected().into_iter().filter(|s| s.id != screen && self.takes_widgets(&s.id));
        others.map(|s| (s.id.clone(), self.title(&s), self.landing(&item, &s.id, None).is_some())).collect()
    }

    /// Leva o widget, com tamanho e opções, para o perfil que vale na outra tela: perto de `spot` ou na primeira posição
    /// livre. Devolve se havia espaço.
    pub fn move_widget(&self, instance: &str, from: &str, to: &str, spot: Option<(i64, i64)>) -> Result<bool, String> {
        let landed = self.item(instance, from).and_then(|item| self.landing(&item, to, spot));
        let Some(landed) = landed else { return Ok(false) };
        // Primeiro entra lá, depois sai daqui: uma falha no meio duplica, não perde.
        self.edit_screen(to, None, |_, layer| layer.widgets.push(landed))?;
        self.remove_widget(instance, from, None)?;
        Ok(true)
    }

    fn item(&self, instance: &str, screen: &str) -> Option<Placement> {
        self.layout(screen)?.1.into_iter().find(|w| w.id == instance)
    }

    /// Nem uma URL nem "Nada".
    fn takes_widgets(&self, screen: &str) -> bool {
        self.page_url(screen).is_none() && self.is_shown(screen)
    }

    fn landing(&self, item: &Placement, screen: &str, spot: Option<(i64, i64)>) -> Option<Placement> {
        let (layer, grid, _) = self.layout_in(screen, None)?;
        grid.landing(item, self.widgets.sizes().get(&item.widget).map(|s| s.min), spot, &layer.widgets)
    }

    /// O ponteiro (em px da página) saiu da tela com um widget: mostra na outra onde ele cairia. `grab` é onde ele segura
    /// o widget (fração, de 0 a 1).
    pub fn carry(&self, instance: &str, screen: &str, pointer: (f64, f64), grab: (f64, f64)) {
        let next = self.is_editing().then(|| self.carried(instance, screen, pointer, grab)).flatten();
        let mut state = self.state.lock().unwrap();
        if state.carrying != next {
            state.carrying = next;
            drop(state);
            self.notify();
        }
    }

    fn carried(&self, instance: &str, from: &str, pointer: (f64, f64), grab: (f64, f64)) -> Option<Carry> {
        let (to, point) = {
            let frames = self.frames.lock().unwrap();
            let source = frames.get(from)?;
            frames.iter().filter(|(id, _)| *id != from).find_map(|(id, frame)| Some((id.clone(), source.point_in(frame, pointer)?)))?
        };
        let item = self.item(instance, from).filter(|_| self.takes_widgets(&to))?;
        let spot = self.layout_in(&to, None)?.1.corner(item.size(), point, grab);
        let landing = self.landing(&item, &to, Some(spot));
        Some(Carry { instance: instance.to_owned(), from: from.to_owned(), to, spot, landing })
    }

    /// O arraste para fora acabou: soltou (`drop`) ou desistiu.
    pub fn end_carry(&self, dropped: bool) -> Result<(), String> {
        let Some(last) = self.state.lock().unwrap().carrying.take() else { return Ok(()) };
        self.notify();
        if dropped && self.is_editing() {
            self.move_widget(&last.instance, &last.from, &last.to, Some(last.spot))?;
        }
        Ok(())
    }

    /// `None` volta aos padrões do arquivo.
    pub fn set_widget_options(&self, instance: &str, options: Option<Options>, screen: &str, profile: Option<&str>) -> Result<(), String> {
        self.edit_screen(screen, profile, |_, layer| {
            if let Some(widget) = layer.widgets.iter_mut().find(|w| w.id == instance) {
                widget.options = options;
            }
        })
    }

    pub fn set_grid(&self, choice: GridChoice, screen: &str, profile: Option<&str>) -> Result<(), String> {
        self.edit_screen(screen, profile, |_, layer| {
            let mut value = json!({
                "rows": choice.rows, "cellMin": choice.cell_min, "cellMax": choice.cell_max, "iconColumns": choice.icon_columns, "iconRows": choice.icon_rows,
            });
            value["widgets"] = json!(layer.widgets);
            // Passa pela leitura, que limita os números.
            *layer = ScreenWidgets::from_value(&value);
        })
    }

    /// Nova disposição arrastada na página: só a posição e o tamanho valem, e o que não couber volta para um lugar livre.
    pub fn arrange_widgets(&self, items: &[Value], screen: &str) -> Result<(), String> {
        let sizes = self.widgets.sizes();
        self.edit_screen(screen, None, |grid, layer| {
            let mut moved = layer.widgets.clone();
            for widget in &mut moved {
                let Some(item) = items.iter().find(|item| item["id"] == widget.id) else { continue };
                let number = |key: &str, current: i64| item[key].as_i64().unwrap_or(current);
                (widget.x, widget.y) = (number("x", widget.x), number("y", widget.y));
                (widget.w, widget.h) = (number("w", widget.w), number("h", widget.h));
            }
            layer.widgets = grid.arrange(&moved, &sizes);
        })
    }

    pub fn is_editing(&self) -> bool {
        self.state.lock().unwrap().editing
    }

    /// "Editar widgets" sobe as janelas como o modo interação; sair dela volta tudo para trás dos ícones.
    pub fn set_editing(&self, on: bool) {
        let mut state = self.state.lock().unwrap();
        if state.settings.enabled && state.editing != on {
            state.editing = on;
            state.interactive &= on;
            drop(state);
            self.notify();
        }
    }

    pub fn desktop_icons(&self) -> bool {
        self.state.lock().unwrap().system.desktop_icons
    }

    /// O Explorador demora a gravar a troca: vale já para a grade.
    pub fn take_note_of_icons(&self, visible: bool) {
        self.state.lock().unwrap().system.desktop_icons = visible;
        self.notify();
    }

    pub fn shortcut_path(&self, instance: &str, screen: &str) -> Option<String> {
        let (layer, ..) = self.layout_in(screen, None)?;
        layer.widgets.iter().find(|w| w.id == instance).and_then(desk_shortcut::path).map(str::to_owned)
    }

    pub fn describe_error(&self, error: &CompileError) -> String {
        describe(&self.language(), error)
    }
}

fn describe(language: &str, error: &CompileError) -> String {
    match error.line {
        _ if error.message == MAC_ONLY => t(language, "Este widget só funciona no Mac").to_owned(),
        Some(line) => t(language, "Linha %lld: %@").replace("%lld", &line.to_string()).replace("%@", &error.message),
        None => error.message.clone(),
    }
}
