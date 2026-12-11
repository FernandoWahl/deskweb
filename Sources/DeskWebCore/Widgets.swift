import Foundation

/// Título, ícone e tamanhos de um widget (embutido ou de arquivo), para a grade e os Ajustes.
public struct WidgetSpec: Equatable {
    public var title: String
    public var symbol: String
    public var defaultSize: WidgetSize
    public var minSize: WidgetSize
    public var maxSize: WidgetSize

    public init(title: String, symbol: String, defaultSize: WidgetSize, minSize: WidgetSize, maxSize: WidgetSize) {
        self.title = title
        self.symbol = symbol
        self.defaultSize = defaultSize
        self.minSize = minSize
        self.maxSize = maxSize
    }

    public init(manifest: WidgetManifest, title: String? = nil) {
        self.init(title: title ?? manifest.name, symbol: manifest.icon, defaultSize: manifest.size.default,
                  minSize: manifest.size.min, maxSize: manifest.size.max)
    }

    /// Tamanhos de todos os embutidos, por id.
    public static var builtIn: [String: WidgetSpec] {
        Dictionary(uniqueKeysWithValues: BuiltInWidget.allCases.map { ($0.rawValue, $0.spec) })
    }
}

/// Widgets que vêm com o app. Os do usuário são arquivos `.widget.vue` (ver WidgetLibrary).
public enum BuiltInWidget: String, Codable, CaseIterable, Identifiable {
    case clock, cpu

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .clock: return String(localized: "Relógio", bundle: .ui)
        case .cpu: return String(localized: "CPU", bundle: .ui)
        }
    }

    public var summary: String {
        switch self {
        case .clock: return String(localized: "Hora e data", bundle: .ui)
        case .cpu: return String(localized: "Uso e gráfico do último minuto (Monitoramento)", bundle: .ui)
        }
    }

    public var symbol: String {
        switch self {
        case .clock: return "clock"
        case .cpu: return "cpu"
        }
    }

    /// Tamanhos em quadros (colunas × linhas).
    public var defaultSize: WidgetSize {
        switch self {
        case .clock: return WidgetSize(w: 2, h: 1)
        case .cpu: return WidgetSize(w: 2, h: 2)
        }
    }

    public var minSize: WidgetSize {
        switch self {
        case .clock: return WidgetSize(w: 2, h: 1)
        case .cpu: return WidgetSize(w: 2, h: 1)
        }
    }

    public var maxSize: WidgetSize {
        switch self {
        case .clock: return WidgetSize(w: 6, h: 3)
        case .cpu: return WidgetSize(w: 4, h: 3)
        }
    }

    public var spec: WidgetSpec {
        WidgetSpec(title: title, symbol: symbol, defaultSize: defaultSize, minSize: minSize, maxSize: maxSize)
    }
}

public struct WidgetSize: Codable, Equatable {
    public var w: Int
    public var h: Int

    public init(w: Int, h: Int) {
        self.w = w
        self.h = h
    }
}

/// Um widget colocado numa tela: posição e tamanho em quadros.
public struct WidgetPlacement: Codable, Equatable, Identifiable {
    /// Id da instância (o mesmo widget pode aparecer mais de uma vez).
    public var id: String
    /// Embutido (`clock`, `cpu`) ou de arquivo (`user:<arquivo>`, `example:<arquivo>`).
    public var widget: String
    public var x: Int, y: Int, w: Int, h: Int
    /// Valores escolhidos em "Opções…" (só widgets de arquivo); o que faltar usa o padrão do arquivo.
    public var options: [String: WidgetOptionValue]?

    public init(id: String = UUID().uuidString, widget: String, x: Int, y: Int, w: Int, h: Int,
                options: [String: WidgetOptionValue]? = nil) {
        self.id = id
        self.widget = widget
        self.x = x; self.y = y; self.w = w; self.h = h
        self.options = options
    }

    func overlaps(_ other: WidgetPlacement) -> Bool {
        x < other.x + other.w && other.x < x + w && y < other.y + other.h && other.y < y + h
    }
}

/// Widgets de uma tela, quantas linhas tem a grade dela e o espaço guardado para os ícones da mesa.
public struct ScreenWidgets: Codable, Equatable {
    public static let rowsRange = 3...12
    public static let iconColumnsRange = 0...4
    public static let gap = 12

    /// Linhas da grade; nil = automático pela altura da tela (quadros de uns 120 pt).
    public var rows: Int? {
        didSet { rows = rows.map(Self.clampRows) }
    }
    public var widgets: [WidgetPlacement]
    /// Colunas reservadas aos ícones da mesa, a partir da direita (0 = nenhuma).
    public var iconColumns: Int {
        didSet { iconColumns = Self.clampIconColumns(iconColumns) }
    }
    /// Linhas reservadas aos ícones, a partir do topo; nil = altura toda.
    public var iconRows: Int? {
        didSet { iconRows = iconRows.map { max(1, $0) } }
    }

    public init(rows: Int? = nil, widgets: [WidgetPlacement] = [], iconColumns: Int = 1, iconRows: Int? = 1) {
        self.rows = rows.map(Self.clampRows)
        self.widgets = widgets
        self.iconColumns = Self.clampIconColumns(iconColumns)
        self.iconRows = iconRows.map { max(1, $0) }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = ScreenWidgets()
        // `iconRows` ausente = padrão (1); presente e null = altura toda.
        let iconRows: Int? = c.contains(.iconRows) ? try c.decodeIfPresent(Int.self, forKey: .iconRows) : base.iconRows
        self.init(rows: try c.decodeIfPresent(Int.self, forKey: .rows),
                  widgets: try c.decodeIfPresent([WidgetPlacement].self, forKey: .widgets) ?? [],
                  iconColumns: try c.decodeIfPresent(Int.self, forKey: .iconColumns) ?? base.iconColumns,
                  iconRows: iconRows)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(rows, forKey: .rows)
        try c.encode(widgets, forKey: .widgets)
        try c.encode(iconColumns, forKey: .iconColumns)
        try c.encode(iconRows, forKey: .iconRows) // null = altura toda
    }

    private enum CodingKeys: String, CodingKey { case rows, widgets, iconColumns, iconRows }

    private static func clampRows(_ value: Int) -> Int {
        min(rowsRange.upperBound, max(rowsRange.lowerBound, value))
    }

    private static func clampIconColumns(_ value: Int) -> Int {
        min(iconColumnsRange.upperBound, max(iconColumnsRange.lowerBound, value))
    }
}

/// A grade de uma tela, em pontos (= px CSS na página). Os quadros são quadrados e encaixam
/// na tela: a altura útil é dividida pelas linhas (o lado do quadro), cabem quantas colunas der
/// e a sobra da largura vira espaço entre as colunas. Telas maiores têm mais quadros.
public struct WidgetGrid: Codable, Equatable {
    public static let marginTop = 56   // barra de menu + folga
    public static let marginSide = 32
    public static let marginBottom = 32
    /// Lado aproximado do quadro no modo automático.
    public static let autoCell = 120.0

    public var columns: Int
    public var rows: Int
    /// Lado do quadro.
    public var cell: Double
    /// Espaço entre colunas (esticado para fechar a largura) e entre linhas.
    public var gapX: Double
    public var gapY: Double
    /// Canto superior esquerdo do primeiro quadro.
    public var originX: Double
    public var originY: Double
    /// Quadros reservados aos ícones da mesa (canto superior direito); nenhum widget entra neles.
    public var reserved: WidgetPlacement?

    /// `iconColumns` × `iconRows` (nil = altura toda) ficam reservados no canto superior direito.
    public init(width: Double, height: Double, layer: ScreenWidgets, iconsVisible: Bool = true) {
        self.init(width: width, height: height, rows: layer.rows,
                  iconColumns: iconsVisible ? layer.iconColumns : 0, iconRows: layer.iconRows)
    }

    public init(width: Double, height: Double, rows wanted: Int? = nil, iconColumns: Int = 1, iconRows: Int? = 1,
                gap: Double = Double(ScreenWidgets.gap)) {
        let usableW = max(0, width - 2 * Double(Self.marginSide))
        let usableH = max(0, height - Double(Self.marginTop + Self.marginBottom))
        let autoRows = Int(((usableH + gap) / (Self.autoCell + gap)).rounded())
        let rows = max(1, wanted ?? autoRows)
        let cell = max(0, (usableH - Double(rows - 1) * gap) / Double(rows))
        let columns = cell > 0 ? max(0, Int((usableW + gap) / (cell + gap))) : 0
        self.rows = cell > 0 && columns > 0 ? rows : 0
        self.columns = self.rows > 0 ? columns : 0
        self.cell = cell
        gapY = gap
        gapX = columns > 1 ? (usableW - Double(columns) * cell) / Double(columns - 1) : gap
        originX = Double(Self.marginSide) + (columns == 1 ? (usableW - cell) / 2 : 0)
        originY = Double(Self.marginTop)
        let reservedW = min(max(0, iconColumns), self.columns)
        let reservedH = min(max(1, iconRows ?? self.rows), self.rows)
        reserved = reservedW > 0 && self.rows > 0
            ? WidgetPlacement(id: "reserved", widget: "reserved", x: self.columns - reservedW, y: 0, w: reservedW, h: reservedH)
            : nil
    }

    /// Cabe na grade, fora da área reservada e sem encostar nos outros (o próprio `id` é ignorado).
    public func fits(_ item: WidgetPlacement, among others: [WidgetPlacement]) -> Bool {
        guard item.w > 0, item.h > 0, item.x >= 0, item.y >= 0,
              item.x + item.w <= columns, item.y + item.h <= rows else { return false }
        if let reserved, item.overlaps(reserved) { return false }
        return !others.contains { $0.id != item.id && $0.overlaps(item) }
    }

    /// Primeira posição livre (linha a linha) para um widget desse tamanho.
    public func firstFree(_ size: WidgetSize, among others: [WidgetPlacement]) -> (x: Int, y: Int)? {
        for y in 0..<max(0, rows) {
            for x in 0..<max(0, columns) {
                let probe = WidgetPlacement(id: "probe", widget: "", x: x, y: y, w: size.w, h: size.h)
                if fits(probe, among: others) { return (x, y) }
            }
        }
        return nil
    }

    /// Ajusta a disposição a esta grade: tamanhos dentro dos limites do widget, quem não cabe
    /// onde estava vai para a primeira posição livre, quem não cabe em lugar nenhum sai.
    /// Widgets sem `specs` (arquivo com erro ou apagado) são mantidos como estão se couberem.
    public func arrange(_ items: [WidgetPlacement], specs: [String: WidgetSpec] = WidgetSpec.builtIn) -> [WidgetPlacement] {
        var placed: [WidgetPlacement] = []
        for var item in items {
            let spec = specs[item.widget]
            if let spec {
                item.w = min(spec.maxSize.w, max(spec.minSize.w, item.w))
                item.h = min(spec.maxSize.h, max(spec.minSize.h, item.h))
            }
            if fits(item, among: placed) {
                placed.append(item)
                continue
            }
            let minimum = spec?.minSize ?? WidgetSize(w: item.w, h: item.h)
            for size in [WidgetSize(w: item.w, h: item.h), minimum] {
                if let spot = firstFree(size, among: placed) {
                    item.x = spot.x; item.y = spot.y; item.w = size.w; item.h = size.h
                    placed.append(item)
                    break
                }
            }
        }
        return placed
    }
}

/// Um widget de arquivo como a página precisa: o código compilado (ou o erro) e os limites de tamanho.
public struct WidgetPageDefinition: Codable, Equatable {
    public var name: String
    /// Corpo de função `(Vue) => componente`; nil quando o arquivo tem erro.
    public var code: String?
    public var css: String?
    public var min: WidgetSize
    public var max: WidgetSize
    /// Valores das opções sem nada escolhido.
    public var defaults: [String: WidgetOptionValue]
    /// "Linha 18: ..." quando não compilou.
    public var error: String?

    public init(name: String, code: String?, css: String?, min: WidgetSize, max: WidgetSize,
                defaults: [String: WidgetOptionValue] = [:], error: String? = nil) {
        self.name = name
        self.code = code
        self.css = css
        self.min = min
        self.max = max
        self.defaults = defaults
        self.error = error
    }

    public init(_ widget: LibraryWidget) {
        if let compiled = widget.compiled {
            self.init(name: widget.title, code: compiled.code, css: compiled.css, min: compiled.manifest.size.min,
                      max: compiled.manifest.size.max, defaults: compiled.manifest.defaults)
        } else {
            self.init(name: widget.title, code: nil, css: nil, min: WidgetSize(w: 1, h: 1),
                      max: WidgetSize(w: 12, h: 12), error: widget.error?.text)
        }
    }
}

/// O que a página recebe sobre a camada de widgets da tela (só no JavaScript, em `window.deskweb.widgets`).
public struct WidgetLayer: Codable, Equatable {
    public var grid: WidgetGrid
    public var items: [WidgetPlacement]
    /// Modo "Editar widgets": a página mostra a grade e deixa arrastar.
    public var editing: Bool
    /// Widgets de arquivo usados nesta tela, por id.
    public var definitions: [String: WidgetPageDefinition]

    public init(grid: WidgetGrid, items: [WidgetPlacement], editing: Bool, definitions: [String: WidgetPageDefinition] = [:]) {
        self.grid = grid
        self.items = items
        self.editing = editing
        self.definitions = definitions
    }
}

/// Mensagem da página para o app (`window.webkit.messageHandlers.deskweb.postMessage`).
public enum PageMessage: Equatable {
    /// Nova disposição depois de arrastar ou redimensionar.
    case layout([WidgetPlacement])
    /// Sair do modo "Editar widgets" (Esc ou "Concluir").
    case doneEditing

    /// `{type: "layout", items: [...]}` ou `{type: "doneEditing"}`; qualquer outra coisa é ignorada.
    public static func parse(_ body: Any) -> PageMessage? {
        guard let object = body as? [String: Any], let type = object["type"] as? String else { return nil }
        switch type {
        case "doneEditing":
            return .doneEditing
        case "layout":
            guard let items = object["items"], JSONSerialization.isValidJSONObject(items),
                  let data = try? JSONSerialization.data(withJSONObject: items),
                  let placements = try? JSONDecoder().decode([WidgetPlacement].self, from: data) else { return nil }
            return .layout(placements)
        default:
            return nil
        }
    }
}
