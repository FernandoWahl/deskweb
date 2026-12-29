import Foundation

/// Título, ícone e tamanhos de um widget de arquivo, para a grade e os Ajustes.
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
    /// Widget de arquivo: `user:<arquivo>` (sem `.widget.vue`).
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
    /// Tamanho do quadro no modo automático: limites possíveis e padrão (pt).
    public static let cellRange = 60...240
    public static let defaultCellMin = 80
    public static let defaultCellMax = 112

    /// Linhas da grade; nil = automático, com o quadro entre `cellMin` e `cellMax`.
    public var rows: Int? {
        didSet { rows = rows.map(Self.clampRows) }
    }
    /// Menor e maior lado do quadro no modo automático (pt); nil = padrão.
    public var cellMin: Int? {
        didSet { cellMin = cellMin.map(Self.clampCell) }
    }
    public var cellMax: Int? {
        didSet { cellMax = cellMax.map(Self.clampCell) }
    }
    /// Faixa que vale (mínimo nunca acima do máximo).
    public var cellLimits: ClosedRange<Int> {
        let low = cellMin ?? Self.defaultCellMin
        let high = cellMax ?? Self.defaultCellMax
        return min(low, high)...max(low, high)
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

    public init(rows: Int? = nil, widgets: [WidgetPlacement] = [], iconColumns: Int = 1, iconRows: Int? = 1,
                cellMin: Int? = nil, cellMax: Int? = nil) {
        self.rows = rows.map(Self.clampRows)
        self.cellMin = cellMin.map(Self.clampCell)
        self.cellMax = cellMax.map(Self.clampCell)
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
                  iconRows: iconRows,
                  cellMin: try c.decodeIfPresent(Int.self, forKey: .cellMin),
                  cellMax: try c.decodeIfPresent(Int.self, forKey: .cellMax))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(rows, forKey: .rows)
        try c.encode(widgets, forKey: .widgets)
        try c.encode(iconColumns, forKey: .iconColumns)
        try c.encode(iconRows, forKey: .iconRows) // null = altura toda
        try c.encodeIfPresent(cellMin, forKey: .cellMin)
        try c.encodeIfPresent(cellMax, forKey: .cellMax)
    }

    private enum CodingKeys: String, CodingKey { case rows, widgets, iconColumns, iconRows, cellMin, cellMax }

    private static func clampCell(_ value: Int) -> Int {
        min(cellRange.upperBound, max(cellRange.lowerBound, value))
    }

    private static func clampRows(_ value: Int) -> Int {
        min(rowsRange.upperBound, max(rowsRange.lowerBound, value))
    }

    private static func clampIconColumns(_ value: Int) -> Int {
        min(iconColumnsRange.upperBound, max(iconColumnsRange.lowerBound, value))
    }
}

/// A grade de uma tela, em pontos (= px CSS na página). Ocupa toda a área útil (dentro das margens), com o
/// mesmo espaço entre linhas e entre colunas: a altura útil é dividida pelas linhas e a largura pelas colunas.
/// As colunas saem da altura do quadro, então ele fica quase quadrado (a diferença é de poucos pontos).
/// No modo automático, as linhas e as colunas deixam o quadro entre o mínimo e o máximo da tela.
public struct WidgetGrid: Codable, Equatable {
    public static let marginTop = 56   // barra de menu + folga
    public static let marginSide = 32
    public static let marginBottom = 32

    public var columns: Int
    public var rows: Int
    /// Altura do quadro.
    public var cell: Double
    /// Largura do quadro (quase igual à altura).
    public var cellWidth: Double
    /// Espaço entre colunas e entre linhas (iguais).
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
                  iconColumns: iconsVisible ? layer.iconColumns : 0, iconRows: layer.iconRows,
                  cellLimits: layer.cellLimits)
    }

    public init(width: Double, height: Double, rows wanted: Int? = nil, iconColumns: Int = 1, iconRows: Int? = 1,
                cellLimits: ClosedRange<Int> = ScreenWidgets.defaultCellMin...ScreenWidgets.defaultCellMax,
                gap: Double = Double(ScreenWidgets.gap)) {
        let usableW = max(0, width - 2 * Double(Self.marginSide))
        let usableH = max(0, height - Double(Self.marginTop + Self.marginBottom))
        let low = Double(cellLimits.lowerBound), high = Double(cellLimits.upperBound)
        // Linhas: as escolhidas, ou as que deixam o quadro mais perto do meio da faixa, dentro dela se der.
        let rows = max(1, wanted ?? Self.count(usableH, low: low, high: high, gap: gap))
        let cell = max(0, (usableH - Double(rows - 1) * gap) / Double(rows))
        // Colunas: as que deixam a largura do quadro mais perto da altura (fica quase quadrado).
        var columns = cell > 0 ? Int(((usableW + gap) / (cell + gap)).rounded()) : 0
        if wanted == nil { columns = Self.clamp(columns, usableW, low: low, high: high, gap: gap) }
        columns = max(cell > 0 && usableW > 0 ? 1 : 0, columns)
        let cellWidth = columns > 0 ? (usableW - Double(columns - 1) * gap) / Double(columns) : 0
        self.rows = cell > 0 && cellWidth > 0 ? rows : 0
        self.columns = self.rows > 0 ? columns : 0
        self.cell = cell
        self.cellWidth = max(0, cellWidth)
        gapY = gap
        gapX = gap
        originX = Double(Self.marginSide)
        originY = Double(Self.marginTop)
        let reservedW = min(max(0, iconColumns), self.columns)
        let reservedH = min(max(1, iconRows ?? self.rows), self.rows)
        reserved = reservedW > 0 && self.rows > 0
            ? WidgetPlacement(id: "reserved", widget: "reserved", x: self.columns - reservedW, y: 0, w: reservedW, h: reservedH)
            : nil
    }

    /// Quantos quadros cabem em `length` com o lado perto do meio de `low`...`high` (e dentro da faixa, se der).
    static func count(_ length: Double, low: Double, high: Double, gap: Double) -> Int {
        let target = Int(((length + gap) / ((low + high) / 2 + gap)).rounded())
        return clamp(target, length, low: low, high: high, gap: gap)
    }

    /// Limita `count` para o lado do quadro ficar entre `low` e `high`; se a faixa não couber, fica como está.
    static func clamp(_ count: Int, _ length: Double, low: Double, high: Double, gap: Double) -> Int {
        let fewest = Int(((length + gap) / (high + gap)).rounded(.up))  // lado ≤ high
        let most = Int(((length + gap) / (low + gap)).rounded(.down))   // lado ≥ low
        guard fewest <= most else { return max(1, count) }
        return max(1, min(most, max(fewest, count)))
    }

    /// Quadro sob um ponto da página (em pontos, a partir do canto superior esquerdo);
    /// nil fora da grade ou no espaço entre quadros.
    public func cell(atX px: Double, y py: Double) -> (x: Int, y: Int)? {
        guard columns > 0, rows > 0, cell > 0 else { return nil }
        let dx = px - originX, dy = py - originY
        guard dx >= 0, dy >= 0 else { return nil }
        let x = Int(dx / (cellWidth + gapX)), y = Int(dy / (cell + gapY))
        guard x < columns, y < rows,
              dx - Double(x) * (cellWidth + gapX) <= cellWidth,
              dy - Double(y) * (cell + gapY) <= cell else { return nil }
        return (x, y)
    }

    /// Widget sob um ponto da página: inclui o espaço entre os quadros que ele ocupa.
    public func item(atX px: Double, y py: Double, among items: [WidgetPlacement]) -> WidgetPlacement? {
        items.first { item in
            let f = frame(of: item)
            return px >= f.x && px <= f.x + f.width && py >= f.y && py <= f.y + f.height
        }
    }

    /// O retângulo do widget na página, em pontos a partir do canto superior esquerdo.
    public func frame(of item: WidgetPlacement) -> (x: Double, y: Double, width: Double, height: Double) {
        (originX + Double(item.x) * (cellWidth + gapX), originY + Double(item.y) * (cell + gapY),
         Double(item.w) * cellWidth + Double(item.w - 1) * gapX, Double(item.h) * cell + Double(item.h - 1) * gapY)
    }

    /// Tamanhos (dentro de `min`...`max`) que cabem com o canto superior esquerdo de `item` parado.
    public func sizes(for item: WidgetPlacement, min: WidgetSize, max: WidgetSize, among others: [WidgetPlacement]) -> [WidgetSize] {
        var result: [WidgetSize] = []
        guard min.h <= max.h, min.w <= max.w else { return [] }
        for h in min.h...max.h {
            for w in min.w...max.w {
                var probe = item
                probe.w = w
                probe.h = h
                if fits(probe, among: others) { result.append(WidgetSize(w: w, h: h)) }
            }
        }
        return result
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

    /// Quadro do canto superior esquerdo de um widget segurado em `grab` (fração dele, de 0 a 1), com o ponteiro neste
    /// ponto da página. Fora da grade, o quadro mais perto em que ele ainda cabe inteiro.
    public func corner(of size: WidgetSize, atX px: Double, y py: Double, grab: (x: Double, y: Double)) -> (x: Int, y: Int) {
        func index(_ point: Double, _ grab: Double, origin: Double, side: Double, gap: Double, span: Int, count: Int) -> Int {
            guard side > 0, count > span else { return 0 }
            let length = Double(span) * side + Double(span - 1) * gap
            let index = ((point - grab * length - origin) / (side + gap)).rounded()
            return Int(min(Double(count - span), max(0, index)))
        }
        return (index(px, grab.x, origin: originX, side: cellWidth, gap: gapX, span: size.w, count: columns),
                index(py, grab.y, origin: originY, side: cell, gap: gapY, span: size.h, count: rows))
    }

    /// Onde um widget vindo de outra tela fica: no quadro `spot` ou na posição livre mais perto dele (sem `spot`, na
    /// primeira livre), no tamanho que tem ou no mínimo dele. nil sem espaço. Troca o id se já houver um igual aqui.
    public func landing(of item: WidgetPlacement, spec: WidgetSpec?, near spot: (x: Int, y: Int)? = nil,
                        among others: [WidgetPlacement]) -> WidgetPlacement? {
        var landed = item
        if others.contains(where: { $0.id == item.id }) { landed.id = UUID().uuidString }
        for size in [WidgetSize(w: item.w, h: item.h), spec?.minSize].compactMap({ $0 }) {
            guard let free = spot.flatMap({ nearestFree(size, to: $0, among: others) }) ?? firstFree(size, among: others) else { continue }
            landed.x = free.x; landed.y = free.y; landed.w = size.w; landed.h = size.h
            return landed
        }
        return nil
    }

    private func nearestFree(_ size: WidgetSize, to spot: (x: Int, y: Int), among others: [WidgetPlacement]) -> (x: Int, y: Int)? {
        var best: (x: Int, y: Int, distance: Int)?
        for y in 0..<max(0, rows) {
            for x in 0..<max(0, columns) {
                let distance = (x - spot.x) * (x - spot.x) + (y - spot.y) * (y - spot.y)
                guard distance < best?.distance ?? .max else { continue }
                if fits(WidgetPlacement(id: "probe", widget: "", x: x, y: y, w: size.w, h: size.h), among: others) { best = (x, y, distance) }
            }
        }
        return best.map { ($0.x, $0.y) }
    }

    /// Ajusta a disposição a esta grade: tamanhos dentro dos limites do widget, quem não cabe
    /// onde estava vai para a primeira posição livre, quem não cabe em lugar nenhum sai.
    /// Widgets sem `specs` (arquivo com erro ou apagado) são mantidos como estão se couberem.
    public func arrange(_ items: [WidgetPlacement], specs: [String: WidgetSpec] = [:]) -> [WidgetPlacement] {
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
    /// O que abre ao clicar no widget (`open` do manifesto).
    public var open: String?

    public init(name: String, code: String?, css: String?, min: WidgetSize, max: WidgetSize,
                defaults: [String: WidgetOptionValue] = [:], error: String? = nil, open: String? = nil) {
        self.open = open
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
                      max: compiled.manifest.size.max, defaults: compiled.manifest.defaults, open: compiled.manifest.open)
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
    /// Atalhos de app, pasta e arquivo, pelo id da instância.
    public var shortcuts: [String: ShortcutTile]
    /// Widget arrastado de outra tela, com o ponteiro sobre esta.
    public var incoming: IncomingWidget?

    public init(grid: WidgetGrid, items: [WidgetPlacement], editing: Bool, definitions: [String: WidgetPageDefinition] = [:],
                shortcuts: [String: ShortcutTile] = [:], incoming: IncomingWidget? = nil) {
        self.grid = grid
        self.items = items
        self.editing = editing
        self.definitions = definitions
        self.shortcuts = shortcuts
        self.incoming = incoming
    }
}

/// Onde o widget que vem de outra tela cai se for solto agora; `spot` nil = sem espaço nesta tela.
public struct IncomingWidget: Codable, Equatable {
    public var spot: WidgetPlacement?

    public init(spot: WidgetPlacement?) { self.spot = spot }
}

/// Mensagem da página para o app (`window.webkit.messageHandlers.deskweb.postMessage`).
public enum PageMessage: Equatable {
    /// Nova disposição depois de arrastar ou redimensionar.
    case layout([WidgetPlacement])
    /// Sair do modo "Editar widgets" (Esc ou "Concluir").
    case doneEditing
    /// Abrir as opções de uma instância (botão de engrenagem no modo de edição).
    case openOptions(String)
    /// Tirar uma instância da tela (botão de remover no modo de edição, já confirmado na página).
    case removeWidget(String)
    /// Arrastando uma instância para fora da página: o ponteiro, em pontos da página, e onde ele segura o widget (fração, 0...1).
    case carry(String, x: Double, y: Double, grabX: Double, grabY: Double)
    /// O arraste para fora acabou: soltou ou desistiu (voltou para a página, Esc).
    case carryEnd(drop: Bool)
    /// Mostrar o menu para adicionar um widget; `x`/`y` em pontos da página, onde o menu aparece.
    case addWidget(x: Double?, y: Double?)
    /// Abrir os Ajustes na Galeria de Papéis de Parede (botão da tela de boas-vindas).
    case openWallpaperGallery
    /// Abrir um link fora do DeskWeb (`deskweb.open`), só com os esquemas de `ExternalLink`.
    case open(URL)
    /// Abrir um app pelo id (`deskweb.openApp`).
    case openApp(String)
    /// Ir para a sessão de um agente (`deskweb.openAgent`): a aba do iTerm ou, nos outros, o app.
    case openAgent(String)
    /// Clique num botão de um aviso (`deskweb.answer(id, resposta)`).
    case answer(String, String)
    /// Clique num atalho de app, pasta ou arquivo (id da instância).
    case openShortcut(String)
    /// Comando para o que está tocando (`deskweb.media(acao, posicao)`).
    case media(NowPlayingCommand)
    /// Trocar ou soltar o perfil (`deskweb.profile(acao, { id, where, widget })`).
    case profile(ProfileCommand)

    /// `{type: "layout", items: [...]}`, `{type: "doneEditing"}`, `{type: "openOptions", id}`, `{type: "removeWidget", id}`
    /// ou `{type: "addWidget", x?, y?}`; qualquer outra coisa é ignorada.
    public static func parse(_ body: Any) -> PageMessage? {
        guard let object = body as? [String: Any], let type = object["type"] as? String else { return nil }
        let id = (object["id"] as? String).flatMap { $0.isEmpty || $0.count > 200 ? nil : $0 }
        let number = { (key: String) -> Double? in (object[key] as? NSNumber)?.doubleValue.isFinite == true ? (object[key] as? NSNumber)?.doubleValue : nil }
        switch type {
        case "doneEditing":
            return .doneEditing
        case "openOptions":
            return id.map(PageMessage.openOptions)
        case "removeWidget":
            return id.map(PageMessage.removeWidget)
        case "carry":
            guard let id, let x = number("x"), let y = number("y"), let grabX = number("grabX"), let grabY = number("grabY") else { return nil }
            return .carry(id, x: x, y: y, grabX: min(1, max(0, grabX)), grabY: min(1, max(0, grabY)))
        case "carryEnd":
            return .carryEnd(drop: object["drop"] as? Bool ?? false)
        case "addWidget":
            return .addWidget(x: number("x"), y: number("y"))
        case "layout":
            guard let items = object["items"], JSONSerialization.isValidJSONObject(items),
                  let data = try? JSONSerialization.data(withJSONObject: items),
                  let placements = try? JSONDecoder().decode([WidgetPlacement].self, from: data) else { return nil }
            return .layout(placements)
        case "openWallpaperGallery":
            return .openWallpaperGallery
        case "open":
            return (object["url"] as? String).flatMap(ExternalLink.url).map(PageMessage.open)
        case "openApp":
            return id.flatMap(ExternalLink.bundleID).map(PageMessage.openApp)
        case "openAgent":
            return id.map(PageMessage.openAgent)
        case "answer":
            guard let id, let answer = object["answer"] as? String else { return nil }
            return .answer(id, answer)
        case "openShortcut":
            return id.map(PageMessage.openShortcut)
        case "media":
            let position = (object["position"] as? NSNumber)?.doubleValue
            return (object["action"] as? String).flatMap { NowPlayingCommand(action: $0, position: position) }.map(PageMessage.media)
        case "profile":
            return ProfileCommand(object).map(PageMessage.profile)
        default:
            return nil
        }
    }
}
