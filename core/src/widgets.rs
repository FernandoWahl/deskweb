//! Widgets de cada tela e a grade em que eles encaixam (Widgets.swift). Mesmo formato do Mac, para o backup servir nos dois.

use crate::profiles::new_id;
use crate::settings::{Options, read};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};
use std::ops::RangeInclusive;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Size {
    pub w: i64,
    pub h: i64,
}

/// Menor e maior tamanho de um widget e o de quando ele entra na tela.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Sizes {
    pub default: Size,
    pub min: Size,
    pub max: Size,
}

/// Um widget colocado numa tela: posição e tamanho em quadros.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Placement {
    /// O mesmo widget pode aparecer mais de uma vez.
    pub id: String,
    /// `user:<arquivo>` (sem `.widget.vue`) ou um atalho (`deskweb.app`).
    pub widget: String,
    pub x: i64,
    pub y: i64,
    pub w: i64,
    pub h: i64,
    /// O que a pessoa mudou em "Opções…"; o que faltar usa o padrão do arquivo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub options: Option<Options>,
}

impl Placement {
    pub fn new(widget: &str, (x, y): (i64, i64), size: Size) -> Self {
        Self { id: new_id(), widget: widget.to_owned(), x, y, w: size.w, h: size.h, options: None }
    }

    pub fn size(&self) -> Size {
        Size { w: self.w, h: self.h }
    }

    fn overlaps(&self, other: &Self) -> bool {
        self.x < other.x + other.w && other.x < self.x + self.w && self.y < other.y + other.h && other.y < self.y + self.h
    }
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ScreenWidgets {
    /// Linhas da grade; sem valor, automático, com o quadro entre `cell_min` e `cell_max`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub rows: Option<i64>,
    pub widgets: Vec<Placement>,
    /// Colunas guardadas para os ícones da mesa (0 = nenhuma).
    pub icon_columns: i64,
    /// Linhas guardadas, a partir do topo; nulo é a altura toda.
    pub icon_rows: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cell_min: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cell_max: Option<i64>,
}

const ROWS: RangeInclusive<i64> = 3..=12;
const ICON_COLUMNS: RangeInclusive<i64> = 0..=4;
/// Lado do quadro, em px da página.
const CELL: RangeInclusive<i64> = 60..=240;
const CELL_DEFAULT: (i64, i64) = (80, 112);

fn within(value: i64, range: RangeInclusive<i64>) -> i64 {
    value.clamp(*range.start(), *range.end())
}

impl Default for ScreenWidgets {
    fn default() -> Self {
        Self::from_value(&Value::Null)
    }
}

impl ScreenWidgets {
    pub fn from_value(value: &Value) -> Self {
        // Um widget ilegível não leva os outros.
        let widgets = value["widgets"].as_array().into_iter().flatten().filter_map(|w| Placement::deserialize(w).ok());
        Self {
            rows: read(value, "rows").map(|n| within(n, ROWS)),
            widgets: widgets.collect(),
            icon_columns: within(read(value, "iconColumns").unwrap_or(1), ICON_COLUMNS),
            // O Windows enche a primeira coluna de cima a baixo: sem escolha, ela fica toda guardada.
            icon_rows: read(value, "iconRows").map(|n: i64| n.max(1)),
            cell_min: read(value, "cellMin").map(|n| within(n, CELL)),
            cell_max: read(value, "cellMax").map(|n| within(n, CELL)),
        }
    }

    /// Faixa do lado do quadro, com o mínimo nunca acima do máximo.
    fn cell_limits(&self) -> (f64, f64) {
        let (low, high) = (self.cell_min.unwrap_or(CELL_DEFAULT.0), self.cell_max.unwrap_or(CELL_DEFAULT.1));
        (low.min(high) as f64, low.max(high) as f64)
    }
}

/// O retângulo da página em que a grade fica: a tela sem a barra de tarefas.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize)]
pub struct Bounds {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

/// A grade de uma tela, em px da página. Ocupa toda a área útil, com o mesmo espaço entre linhas e entre colunas: a
/// altura é dividida pelas linhas, e as colunas saem da altura do quadro, que fica quase quadrado.
#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Grid {
    pub columns: i64,
    pub rows: i64,
    /// Altura do quadro.
    pub cell: f64,
    pub cell_width: f64,
    pub gap_x: f64,
    pub gap_y: f64,
    pub origin_x: f64,
    pub origin_y: f64,
    /// Quadros dos ícones da mesa; nenhum widget entra neles.
    pub reserved: Option<Placement>,
}

const GAP: f64 = 12.0;
const MARGIN: f64 = 32.0;

impl Grid {
    pub fn new(bounds: Bounds, layer: &ScreenWidgets, icons_visible: bool) -> Self {
        let (low, high) = layer.cell_limits();
        let width = (bounds.width - 2.0 * MARGIN).max(0.0);
        let height = (bounds.height - 2.0 * MARGIN).max(0.0);
        // As escolhidas, ou as que deixam o quadro mais perto do meio da faixa.
        let automatic = || clamp_count(((height + GAP) / ((low + high) / 2.0 + GAP)).round() as i64, height, low, high);
        let rows = layer.rows.unwrap_or_else(automatic).max(1);
        let cell = ((height - (rows - 1) as f64 * GAP) / rows as f64).max(0.0);
        if cell == 0.0 || width == 0.0 {
            return Self { columns: 0, rows: 0, cell: 0.0, cell_width: 0.0, gap_x: GAP, gap_y: GAP, origin_x: 0.0, origin_y: 0.0, reserved: None };
        }
        // As que deixam a largura mais perto da altura.
        let mut columns = ((width + GAP) / (cell + GAP)).round() as i64;
        if layer.rows.is_none() {
            columns = clamp_count(columns, width, low, high);
        }
        let columns = columns.max(1);
        let icons = Size {
            w: if icons_visible { layer.icon_columns.min(columns) } else { 0 },
            h: layer.icon_rows.unwrap_or(rows).min(rows),
        };
        // No Windows os ícones começam pela esquerda.
        let reserved = (icons.w > 0).then(|| Placement { id: "reserved".into(), ..Placement::new("reserved", (0, 0), icons) });
        Self {
            columns,
            rows,
            cell,
            cell_width: (width - (columns - 1) as f64 * GAP) / columns as f64,
            gap_x: GAP,
            gap_y: GAP,
            origin_x: bounds.x + MARGIN,
            origin_y: bounds.y + MARGIN,
            reserved,
        }
    }

    /// Quadro sob um ponto da página; nada fora da grade ou no espaço entre quadros.
    pub fn cell_at(&self, x: f64, y: f64) -> Option<(i64, i64)> {
        let (dx, dy) = (x - self.origin_x, y - self.origin_y);
        let (step_x, step_y) = (self.cell_width + self.gap_x, self.cell + self.gap_y);
        let (column, row) = ((dx / step_x).floor(), (dy / step_y).floor());
        let inside = dx >= 0.0 && dy >= 0.0 && (column as i64) < self.columns && (row as i64) < self.rows;
        let on_cell = dx - column * step_x <= self.cell_width && dy - row * step_y <= self.cell;
        (inside && on_cell).then_some((column as i64, row as i64))
    }

    /// Widget sob um ponto da página, contando o espaço entre os quadros que ele ocupa.
    pub fn item_at<'a>(&self, x: f64, y: f64, items: &'a [Placement]) -> Option<&'a Placement> {
        let covers = |origin: f64, step: f64, gap: f64, start: i64, count: i64, point: f64| {
            let from = origin + start as f64 * step;
            point >= from && point <= from + count as f64 * step - gap
        };
        items.iter().find(|item| {
            covers(self.origin_x, self.cell_width + self.gap_x, self.gap_x, item.x, item.w, x)
                && covers(self.origin_y, self.cell + self.gap_y, self.gap_y, item.y, item.h, y)
        })
    }

    /// Cabe na grade, fora do espaço dos ícones e sem encostar nos outros (o próprio `id` não conta).
    pub fn fits(&self, item: &Placement, others: &[Placement]) -> bool {
        item.w > 0
            && item.h > 0
            && item.x >= 0
            && item.y >= 0
            && item.x + item.w <= self.columns
            && item.y + item.h <= self.rows
            && !self.reserved.as_ref().is_some_and(|r| r.overlaps(item))
            && !others.iter().any(|o| o.id != item.id && o.overlaps(item))
    }

    /// Primeira posição livre, linha a linha.
    pub fn first_free(&self, size: Size, others: &[Placement]) -> Option<(i64, i64)> {
        let mut probe = Placement { id: "probe".into(), ..Placement::new("", (0, 0), size) };
        (0..self.rows).flat_map(|y| (0..self.columns).map(move |x| (x, y))).find(|&(x, y)| {
            (probe.x, probe.y) = (x, y);
            self.fits(&probe, others)
        })
    }

    /// Onde pôr: em `spot`, se couber, ou na primeira posição livre. Vale o primeiro dos tamanhos que tiver lugar.
    pub fn place(&self, sizes: &[Size], spot: Option<(i64, i64)>, others: &[Placement]) -> Option<((i64, i64), Size)> {
        let here = spot.and_then(|at| {
            let fits = |size: &&Size| self.fits(&Placement { id: "probe".into(), ..Placement::new("", at, **size) }, others);
            sizes.iter().find(fits).map(|size| (at, *size))
        });
        here.or_else(|| sizes.iter().find_map(|size| Some((self.first_free(*size, others)?, *size))))
    }

    /// Tamanhos em que o widget cabe sem sair do canto em que está.
    pub fn sizes(&self, item: &Placement, limits: &Sizes, others: &[Placement]) -> Vec<Size> {
        let all = (limits.min.h..=limits.max.h).flat_map(|h| (limits.min.w..=limits.max.w).map(move |w| Size { w, h }));
        all.filter(|size| self.fits(&Placement { w: size.w, h: size.h, ..item.clone() }, others)).collect()
    }

    /// Ajusta a disposição a esta grade: quem não cabe onde estava vai para a primeira posição livre, e quem não cabe em
    /// lugar nenhum sai. Sem `limits` (arquivo com erro ou apagado), o tamanho fica como está.
    pub fn arrange(&self, items: &[Placement], limits: &HashMap<String, Sizes>) -> Vec<Placement> {
        let mut placed: Vec<Placement> = Vec::new();
        for item in items {
            let mut item = item.clone();
            let limits = limits.get(&item.widget);
            if let Some(Sizes { min, max, .. }) = limits {
                (item.w, item.h) = (item.w.clamp(min.w, max.w), item.h.clamp(min.h, max.h));
            }
            if !self.fits(&item, &placed) {
                let sizes = [item.size(), limits.map_or(item.size(), |l| l.min)];
                let Some((spot, size)) = self.place(&sizes, None, &placed) else { continue };
                item = Placement { x: spot.0, y: spot.1, w: size.w, h: size.h, ..item };
            }
            placed.push(item);
        }
        placed
    }
}

/// Limita `count` para o lado do quadro ficar entre `low` e `high`; se a faixa não couber, fica como está.
fn clamp_count(count: i64, length: f64, low: f64, high: f64) -> i64 {
    let fewest = ((length + GAP) / (high + GAP)).ceil() as i64;
    let most = ((length + GAP) / (low + GAP)).floor() as i64;
    if fewest <= most { count.clamp(fewest, most).max(1) } else { count.max(1) }
}

/// O que a página recebe em `window.deskweb.widgets`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Layer {
    pub grid: Grid,
    pub items: Vec<Placement>,
    /// "Editar widgets": a página mostra a grade e deixa arrastar.
    pub editing: bool,
    /// Código (ou erro) de cada widget de arquivo desta tela, pelo id.
    pub definitions: BTreeMap<String, Value>,
    /// Atalhos de app, pasta e arquivo, pelo id da instância.
    pub shortcuts: BTreeMap<String, Value>,
}

/// No lugar de um widget que não dá para mostrar.
pub fn broken(name: &str, error: &str) -> Value {
    json!({ "name": name, "min": { "w": 1, "h": 1 }, "max": { "w": 12, "h": 12 }, "defaults": {}, "error": error })
}

#[cfg(test)]
mod tests {
    use super::*;

    const FULL_HD: Bounds = Bounds { x: 0.0, y: 0.0, width: 1920.0, height: 1032.0 };

    fn limits(min: (i64, i64), max: (i64, i64)) -> Sizes {
        let size = |(w, h)| Size { w, h };
        Sizes { default: size(min), min: size(min), max: size(max) }
    }

    fn item(id: &str, x: i64, y: i64, w: i64, h: i64) -> Placement {
        Placement { id: id.into(), ..Placement::new("user:a", (x, y), Size { w, h }) }
    }

    #[test]
    fn fills_the_screen_with_almost_square_cells_inside_the_limits() {
        let layer = ScreenWidgets::default();
        let grid = Grid::new(FULL_HD, &layer, true);
        assert!((80.0..=112.0).contains(&grid.cell) && (80.0..=112.0).contains(&grid.cell_width), "{grid:?}");
        let right = grid.origin_x + grid.columns as f64 * (grid.cell_width + GAP) - GAP;
        assert!((right - (1920.0 - MARGIN)).abs() < 0.01);
        assert_eq!(grid.reserved.as_ref().map(|r| (r.x, r.w, r.h)), Some((0, 1, grid.rows)));
        assert_eq!(Grid::new(FULL_HD, &layer, false).reserved, None);
        assert_eq!(Grid::new(FULL_HD, &ScreenWidgets { rows: Some(4), ..layer.clone() }, true).rows, 4);
        assert_eq!(Grid::new(Bounds::default(), &layer, true).columns, 0);
    }

    #[test]
    fn reads_the_mac_format_and_limits_the_numbers() {
        let saved = json!({ "rows": 40, "iconColumns": 9, "iconRows": 0, "cellMin": 10, "widgets": [
            { "id": "1", "widget": "user:cpu", "x": 1, "y": 0, "w": 2, "h": 1, "options": { "a": 1 } }, { "id": "sem o resto" }] });
        let layer = ScreenWidgets::from_value(&saved);
        assert_eq!((layer.rows, layer.icon_columns, layer.icon_rows, layer.cell_min), (Some(12), 4, Some(1), Some(60)));
        assert_eq!(layer.widgets.len(), 1);
        assert_eq!(ScreenWidgets::from_value(&serde_json::to_value(&layer).unwrap()), layer);
        // O Mac entende `iconRows: null` como a altura toda; ausente, como uma linha.
        assert!(serde_json::to_value(ScreenWidgets::default()).unwrap()["iconRows"].is_null());
    }

    #[test]
    fn finds_the_cell_and_the_item_under_a_point() {
        let grid = Grid::new(FULL_HD, &ScreenWidgets::default(), true);
        let step = grid.cell_width + GAP;
        assert_eq!(grid.cell_at(grid.origin_x + step * 2.0 + 1.0, grid.origin_y + 1.0), Some((2, 0)));
        assert_eq!(grid.cell_at(grid.origin_x + step * 2.0 - 1.0, grid.origin_y + 1.0), None);
        assert_eq!(grid.cell_at(1.0, 1.0), None);
        let items = [item("a", 1, 0, 2, 1)];
        assert!(grid.item_at(grid.origin_x + step * 2.0 - 1.0, grid.origin_y + 1.0, &items).is_some());
        assert!(grid.item_at(grid.origin_x + step * 3.0 + 1.0, grid.origin_y + 1.0, &items).is_none());
    }

    #[test]
    fn arrange_moves_who_does_not_fit_and_drops_who_has_no_place() {
        let layer = ScreenWidgets { rows: Some(3), ..ScreenWidgets::default() };
        let grid = Grid::new(Bounds { width: 900.0, height: 700.0, ..FULL_HD }, &layer, true);
        assert_eq!((grid.columns, grid.rows), (4, 3));
        let sizes = HashMap::from([("user:a".to_owned(), limits((1, 1), (2, 2)))]);
        // Em cima dos ícones, grande demais, em cima do outro e sem lugar.
        let placed = grid.arrange(&[item("a", 0, 0, 1, 1), item("b", 2, 0, 9, 9), item("c", 2, 0, 1, 1), item("d", 0, 0, 2, 2)], &sizes);
        assert_eq!(placed.iter().map(|p| (p.id.as_str(), p.x, p.y, p.w, p.h)).collect::<Vec<_>>(), [
            ("a", 1, 0, 1, 1),
            ("b", 2, 0, 2, 2),
            ("c", 1, 1, 1, 1),
            ("d", 1, 2, 1, 1)
        ]);
        assert_eq!(grid.arrange(&[item("e", 0, 0, 4, 1)], &HashMap::new()), []);
        let one = Size { w: 1, h: 1 };
        assert_eq!(grid.place(&[Size { w: 2, h: 2 }, one], Some((3, 2)), &placed), Some(((3, 2), one)));
        assert_eq!(grid.place(&[one], Some((0, 0)), &placed), Some(((2, 2), one)), "ali ficam os ícones");
        assert_eq!(grid.sizes(&placed[0], &sizes["user:a"], &placed), [Size { w: 1, h: 1 }]);
    }
}
