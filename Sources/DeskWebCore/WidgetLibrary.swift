import Foundation
import JavaScriptCore

// MARK: - Configuração do widget (bloco <widget> do .widget.vue)

/// Valor de uma opção: texto (text, choice, date, color), número ou liga/desliga.
public enum WidgetOptionValue: Codable, Equatable, Hashable {
    case string(String)
    case number(Double)
    case bool(Bool)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let value = try? c.decode(Bool.self) { self = .bool(value) }
        else if let value = try? c.decode(Double.self) { self = .number(value) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .bool(let value): try c.encode(value)
        }
    }

    /// Valor de um JSON já lido; nil para lista, objeto e null.
    public init?(json value: Any) {
        if let number = value as? NSNumber {
            self = CFGetTypeID(number) == CFBooleanGetTypeID() ? .bool(number.boolValue) : .number(number.doubleValue)
        } else if let text = value as? String {
            self = .string(text)
        } else {
            return nil
        }
    }

    public var string: String? { if case .string(let v) = self { return v } else { return nil } }
    public var number: Double? { if case .number(let v) = self { return v } else { return nil } }
    public var bool: Bool? { if case .bool(let v) = self { return v } else { return nil } }
}

public enum WidgetOptionType: String, Codable {
    case text, number, toggle, choice, date, color
}

/// Uma opção que vira campo em "Opções…" nos Ajustes.
public struct WidgetOptionSpec: Codable, Equatable, Identifiable {
    public struct Choice: Codable, Equatable, Hashable {
        public var value: String
        public var label: String
    }

    public var key: String
    public var type: WidgetOptionType
    public var label: String
    public var `default`: WidgetOptionValue
    public var choices: [Choice]?
    public var min: Double?
    public var max: Double?
    public var step: Double?
    public var placeholder: String?
    /// text: campo mascarado (chave, token).
    public var secret: Bool?
    /// text: várias linhas.
    public var multiline: Bool?
    /// text: "time" = seletor de hora, guarda "HH:MM".
    public var format: String?
    /// number: unidade ao lado do campo.
    public var unit: String?
    /// Seção em Opções….
    public var group: String?
    /// Explicação embaixo do campo.
    public var help: String?
    /// text: Salvar fica desligado com o campo vazio.
    public var required: Bool?
    /// text: escolhe uma conta deste serviço (Ajustes › Contas); o valor é o id da conta.
    public var account: String?

    public var id: String { key }
    public var isSecret: Bool { type == .text && secret == true }
    public var isMultiline: Bool { type == .text && multiline == true }
    public var isTime: Bool { type == .text && format == "time" }
    public var isRequired: Bool { type == .text && required == true }
    /// Serviço da conta, se a opção escolhe uma conta (e o app conhece o serviço).
    public var accountService: AccountService? { type == .text ? account.flatMap(AccountService.init(rawValue:)) : nil }

    /// Obrigatório e vazio (só espaços conta como vazio).
    public func isMissing(_ value: WidgetOptionValue?) -> Bool {
        isRequired && (value?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// O valor gravado, se for do tipo certo (e, em `choice`, uma das escolhas); senão o padrão.
    public func resolve(_ value: WidgetOptionValue?) -> WidgetOptionValue {
        guard let value else { return self.default }
        switch (type, value) {
        case (.toggle, .bool), (.text, .string), (.date, .string), (.color, .string):
            return value
        case (.number, .number(let n)):
            return .number(Swift.min(max ?? n, Swift.max(min ?? n, n)))
        case (.choice, .string(let s)) where choices?.contains { $0.value == s } == true:
            return value
        default:
            return self.default
        }
    }
}

/// Campo `platform` do manifesto e do índice da galeria.
public enum WidgetPlatform {
    public static func runsHere(_ platform: String?) -> Bool { platform.map { ["mac", "all"].contains($0) } ?? true }
}

/// Configuração já validada pelo compilador (opções em lista, na ordem do arquivo).
public struct WidgetManifest: Codable, Equatable {
    public struct Sizes: Codable, Equatable {
        public var `default`: WidgetSize
        public var min: WidgetSize
        public var max: WidgetSize
    }

    public var name: String
    public var description: String
    /// SF Symbol
    public var icon: String
    public var size: Sizes
    public var options: [WidgetOptionSpec]
    /// O widget declara que usa a internet.
    public var network: Bool
    /// Quem fez o widget (opcional).
    public var author: String?
    /// Usuário do GitHub de quem fez (opcional).
    public var github: String?
    /// O que abre ao clicar no widget: um link ou `app:<id do app>` (opcional).
    public var open: String?
    /// Só funciona neste sistema ("mac" ou "windows"); nil = funciona nos dois.
    public var platform: String?

    /// Perfil do autor no GitHub, só com um usuário válido.
    public var authorURL: URL? { GitHubProfile.url(from: github) }

    public var defaults: [String: WidgetOptionValue] {
        Dictionary(uniqueKeysWithValues: options.map { ($0.key, $0.default) })
    }
}

public struct CompiledWidget: Equatable {
    public var manifest: WidgetManifest
    /// Corpo de função `(Vue) => componente`
    public var code: String
    public var css: String
}

public struct WidgetCompileError: Error, Equatable {
    public var message: String
    /// Linha no arquivo, quando dá para saber.
    public var line: Int?

    public init(message: String, line: Int? = nil) {
        self.message = message
        self.line = line
    }

    /// "Linha 18: Unexpected token"
    public var text: String { line.map { String(localized: "Linha \($0): \(message)", bundle: .ui) } ?? message }
}

// MARK: - Compilador (Vue no JavaScriptCore)

/// Roda `widget-compiler.js` (gerado de `web/src/compiler`) no JavaScriptCore.
/// Não é thread-safe: use sempre da mesma thread (o app usa a principal).
public final class WidgetCompiler {
    private let context: JSContext
    private let compileFunction: JSValue

    public init(script: String) throws {
        guard let context = JSContext() else { throw WidgetCompileError(message: String(localized: "JavaScriptCore indisponível", bundle: .ui)) }
        var failure: String?
        context.exceptionHandler = { _, exception in failure = exception?.toString() }
        // O compilador do Vue pode avisar no console; o JavaScriptCore puro não tem um.
        context.evaluateScript("var console = { log() {}, info() {}, warn() {}, error() {}, debug() {} };")
        context.evaluateScript(script)
        if let failure { throw WidgetCompileError(message: String(localized: "Compilador de widgets falhou ao carregar: \(failure)", bundle: .ui)) }
        guard let function = context.objectForKeyedSubscript("DeskWidgetCompiler")?.objectForKeyedSubscript("compile"),
              !function.isUndefined else {
            throw WidgetCompileError(message: String(localized: "Compilador de widgets inválido", bundle: .ui))
        }
        self.context = context
        self.compileFunction = function
    }

    public convenience init(contentsOf url: URL) throws {
        try self.init(script: try String(contentsOf: url, encoding: .utf8))
    }

    public func compile(_ source: String, filename: String) -> Result<CompiledWidget, WidgetCompileError> {
        context.exception = nil
        let output = compileFunction.call(withArguments: [source, filename])
        if let exception = context.exception {
            return .failure(WidgetCompileError(message: exception.toString()))
        }
        guard let json = output?.toString(), let data = json.data(using: .utf8),
              let result = try? JSONDecoder().decode(Output.self, from: data) else {
            return .failure(WidgetCompileError(message: String(localized: "Resposta inválida do compilador", bundle: .ui)))
        }
        if result.ok, let manifest = result.manifest, let code = result.code {
            return .success(CompiledWidget(manifest: manifest, code: code, css: result.css ?? ""))
        }
        return .failure(WidgetCompileError(message: result.message ?? String(localized: "Erro desconhecido", bundle: .ui), line: result.line))
    }

    private struct Output: Decodable {
        var ok: Bool
        var manifest: WidgetManifest?
        var code: String?
        var css: String?
        var message: String?
        var line: Int?
    }
}

// MARK: - Biblioteca (pasta de widgets do usuário)

/// Um widget de arquivo da pasta de widgets do DeskWeb (seu ou instalado da galeria).
public struct LibraryWidget: Identifiable, Equatable {
    public static let prefix = "user:"
    public enum Kind: Equatable { case user }

    /// "user:<arquivo>" (sem `.widget.vue`)
    public var id: String
    public var kind: Kind
    public var file: URL
    public var result: Result<CompiledWidget, WidgetCompileError>

    public var fileName: String { file.lastPathComponent }
    public var compiled: CompiledWidget? { try? result.get() }
    public var error: WidgetCompileError? {
        if case .failure(let error) = result { return error }
        return nil
    }

    /// Nome do bloco <widget>; com erro, o nome do arquivo.
    public var title: String {
        compiled?.manifest.name ?? WidgetLibrary.baseName(of: file)
    }

    public var symbol: String { compiled?.manifest.icon ?? "exclamationmark.triangle" }
}

/// Um modelo para "Novo widget" (arquivos em `Resources/widget-templates`).
public struct WidgetTemplate: Identifiable, Equatable {
    public var id: String
    public var file: URL
    public var manifest: WidgetManifest?
    public var title: String { manifest?.name ?? id }
}

/// Lê, compila e gerencia os arquivos `.widget.vue`. Os compilados ficam em cache pela data e tamanho do arquivo.
public final class WidgetLibrary {
    public static let fileExtension = "widget.vue"
    public static let exampleTemplate = "contador-de-dias"

    public let folder: URL
    public let templatesFolder: URL?
    private let compilerScript: URL?
    private let fileManager: FileManager
    private var compiler: WidgetCompiler?
    private var compilerError: WidgetCompileError?
    private var cache: [URL: (stamp: Stamp, result: Result<CompiledWidget, WidgetCompileError>)] = [:]
    public private(set) var widgets: [LibraryWidget] = []
    public private(set) var templates: [WidgetTemplate] = []

    private struct Stamp: Equatable {
        var modified: Date?
        var size: Int?
    }

    /// `folder`: pasta dos widgets do usuário (criada ao precisar). `templatesFolder`: modelos e exemplo do app.
    public init(folder: URL, templatesFolder: URL?, compilerScript: URL?, fileManager: FileManager = .default) {
        self.folder = folder
        self.templatesFolder = templatesFolder
        self.compilerScript = compilerScript
        self.fileManager = fileManager
    }

    /// `~/Library/Application Support/DeskWeb/widgets`
    public static var defaultFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("DeskWeb/widgets", isDirectory: true)
    }

    public func widget(id: String) -> LibraryWidget? {
        widgets.first { $0.id == id }
    }

    /// Relê a pasta e recompila só o que mudou.
    public func reload() {
        templates = files(in: templatesFolder).map { url in
            WidgetTemplate(id: Self.baseName(of: url), file: url, manifest: try? compile(url).get().manifest)
        }
        var list: [LibraryWidget] = []
        for url in files(in: folder) {
            list.append(LibraryWidget(id: "\(LibraryWidget.prefix)\(Self.baseName(of: url))", kind: .user, file: url, result: compile(url)))
        }
        let alive = Set(list.map(\.file) + templates.map(\.file))
        cache = cache.filter { alive.contains($0.key) }
        widgets = list
    }

    /// Compila um arquivo de fora sem copiar (prévia do "Importar").
    public func inspect(_ url: URL) -> Result<CompiledWidget, WidgetCompileError> {
        compile(url)
    }

    /// Novo arquivo a partir de um modelo, com o nome trocado no bloco <widget>. Devolve o arquivo criado.
    @discardableResult
    public func create(name: String, from template: WidgetTemplate) throws -> URL {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw WidgetCompileError(message: String(localized: "Dê um nome ao widget", bundle: .ui)) }
        var source = try String(contentsOf: template.file, encoding: .utf8)
        source = Self.renamed(source, to: String(trimmed.prefix(40)))
        let target = uniqueFile(for: Self.slug(trimmed))
        try ensureFolder()
        try source.write(to: target, atomically: true, encoding: .utf8)
        reload()
        return target
    }

    /// Grava um widget mandado de fora (MCP): arquivo novo com nome único, ou por cima de um widget do usuário
    /// (`replacing` = id "user:<arquivo>"). Grava mesmo com erro de compilação, para quem mandou corrigir.
    @discardableResult
    public func save(source: String, name: String, replacing: String?) throws -> LibraryWidget {
        let target: URL
        if let replacing {
            guard let existing = widget(id: replacing), existing.kind == .user else {
                throw WidgetCompileError(message: "No user widget with id \(replacing)")
            }
            target = existing.file
        } else {
            let slug = Self.slug(name)
            guard !slug.isEmpty else { throw WidgetCompileError(message: "Give the widget a name") }
            target = uniqueFile(for: slug)
        }
        try ensureFolder()
        try source.write(to: target, atomically: true, encoding: .utf8)
        reload()
        guard let saved = widgets.first(where: { $0.file.standardizedFileURL == target.standardizedFileURL }) else {
            throw WidgetCompileError(message: "Saved, but the file was not found in the library")
        }
        return saved
    }

    /// Arquivo que `create(name:)` vai usar (para mostrar antes de criar).
    public func plannedFile(for name: String) -> String {
        uniqueFile(for: Self.slug(name)).lastPathComponent
    }

    /// Copia um `.widget.vue` (ou `.vue`) para a pasta, sem sobrescrever: repete o nome com -2, -3...
    @discardableResult
    public func importFile(_ url: URL) throws -> URL {
        let target = plannedImport(for: url)
        try ensureFolder()
        try fileManager.copyItem(at: url, to: target)
        reload()
        return target
    }

    /// Onde `importFile` vai gravar.
    public func plannedImport(for url: URL) -> URL {
        uniqueFile(for: Self.slug(Self.baseName(of: url)))
    }

    /// Manda o arquivo para o Lixo (dá para recuperar).
    public func delete(_ widget: LibraryWidget) throws {
        try fileManager.trashItem(at: widget.file, resultingItemURL: nil)
        reload()
    }

    public func ensureFolder() throws {
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    // MARK: Auxiliares

    /// "Viagem para Lisboa!" → "viagem-para-lisboa"
    public static func slug(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR")).lowercased()
        var out = ""
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII {
                out.unicodeScalars.append(scalar)
            } else if !out.hasSuffix("-") {
                out += "-"
            }
        }
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "widget" : String(trimmed.prefix(60))
    }

    /// Nome do arquivo sem `.widget.vue` (ou `.vue`).
    public static func baseName(of url: URL) -> String {
        let name = url.lastPathComponent
        for suffix in [".\(fileExtension)", ".vue"] where name.lowercased().hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return url.deletingPathExtension().lastPathComponent
    }

    /// Troca o primeiro `"name": "..."` do bloco <widget> (o JSON continua válido: o nome é escapado).
    public static func renamed(_ source: String, to name: String) -> String {
        guard let block = source.range(of: "<widget>"), let end = source.range(of: "</widget>", range: block.upperBound..<source.endIndex),
              let match = source.range(of: #""name"\s*:\s*"(?:[^"\\]|\\.)*""#, options: .regularExpression, range: block.upperBound..<end.lowerBound),
              let data = try? JSONEncoder().encode(name), let quoted = String(data: data, encoding: .utf8) else { return source }
        return source.replacingCharacters(in: match, with: "\"name\": \(quoted)")
    }

    /// Nome do bloco <widget> de um código (nil se não houver).
    public static func manifestName(in source: String) -> String? {
        guard let block = source.range(of: "<widget>"), let end = source.range(of: "</widget>", range: block.upperBound..<source.endIndex),
              let data = source[block.upperBound..<end.lowerBound].data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["name"] as? String
    }

    /// `<slug>.widget.vue` na pasta, ou `<slug>-2`, `-3`... se já existir.
    public func uniqueFile(for slug: String) -> URL {
        var candidate = folder.appendingPathComponent("\(slug).\(Self.fileExtension)")
        var n = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(slug)-\(n).\(Self.fileExtension)")
            n += 1
        }
        return candidate
    }

    private func files(in folder: URL?) -> [URL] {
        guard let folder, let urls = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        return urls
            .filter { $0.lastPathComponent.lowercased().hasSuffix(".\(Self.fileExtension)") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func stamp(of url: URL) -> Stamp {
        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        return Stamp(modified: attributes?[.modificationDate] as? Date, size: (attributes?[.size] as? NSNumber)?.intValue)
    }

    private func compile(_ url: URL) -> Result<CompiledWidget, WidgetCompileError> {
        let current = stamp(of: url)
        if let cached = cache[url], cached.stamp == current { return cached.result }
        let result: Result<CompiledWidget, WidgetCompileError>
        do {
            let source = try String(contentsOf: url, encoding: .utf8)
            result = try loadedCompiler().compile(source, filename: url.lastPathComponent).flatMap(Self.runningHere)
        } catch let error as WidgetCompileError {
            result = .failure(error)
        } catch {
            result = .failure(WidgetCompileError(message: String(localized: "Não foi possível ler o arquivo: \(error.localizedDescription)", bundle: .ui)))
        }
        cache[url] = (current, result)
        return result
    }

    /// Um widget feito só para o Windows fica com o aviso no lugar, em vez de mostrar dados que não existem aqui.
    private static func runningHere(_ widget: CompiledWidget) -> Result<CompiledWidget, WidgetCompileError> {
        guard WidgetPlatform.runsHere(widget.manifest.platform) else {
            return .failure(WidgetCompileError(message: String(localized: "Este widget só funciona no Windows", bundle: .ui)))
        }
        return .success(widget)
    }

    private func loadedCompiler() throws -> WidgetCompiler {
        if let compiler { return compiler }
        if let compilerError { throw compilerError }
        do {
            guard let compilerScript else { throw WidgetCompileError(message: String(localized: "Compilador de widgets não encontrado no app", bundle: .ui)) }
            let loaded = try WidgetCompiler(contentsOf: compilerScript)
            compiler = loaded
            return loaded
        } catch {
            let failure = error as? WidgetCompileError ?? WidgetCompileError(message: error.localizedDescription)
            compilerError = failure
            throw failure
        }
    }
}
