import Foundation
import JavaScriptCore

// MARK: - Manifesto e Opções de Papel de Parede (bloco <wallpaper> do .wallpaper.vue)

public enum WallpaperCategory: String, CaseIterable, Codable {
    case sky, clock, system, ambient
}

public enum WallpaperCapability: String, CaseIterable, Codable {
    case location, weather, system, agents, network, media
}

public struct WallpaperCityValue: Codable, Equatable, Hashable {
    public var city: String
    public var lat: Double
    public var lon: Double

    public init(city: String, lat: Double, lon: Double) {
        self.city = city
        self.lat = lat
        self.lon = lon
    }
}

/// Valor persistido de uma opção de papel de parede.
public enum WallpaperOptionValue: Codable, Equatable, Hashable {
    case bool(Bool)
    case number(Double)
    case string(String)
    case list([String])
    case city(WallpaperCityValue)
    case null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([String].self) { self = .list(v) }
        else if let v = try? c.decode(WallpaperCityValue.self) { self = .city(v) }
        else { throw DecodingError.typeMismatch(WallpaperOptionValue.self, .init(codingPath: decoder.codingPath, debugDescription: "Valor de opção inválido")) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .list(let v): try c.encode(v)
        case .city(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }

    public var bool: Bool? { if case .bool(let v) = self { return v } else { return nil } }
    public var number: Double? { if case .number(let v) = self { return v } else { return nil } }
    public var string: String? { if case .string(let v) = self { return v } else { return nil } }
    public var list: [String]? { if case .list(let v) = self { return v } else { return nil } }
    public var city: WallpaperCityValue? { if case .city(let v) = self { return v } else { return nil } }
}

public enum WallpaperOptionType: String, Codable {
    case toggle, text, number, range, select, multiselect, city, color, media
}

public struct WallpaperOptionSpec: Equatable, Identifiable {
    public struct Choice: Codable, Equatable, Hashable {
        public var value: String
        public var label: String

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    public var key: String
    public var type: WallpaperOptionType
    public var label: String
    public var `default`: WallpaperOptionValue
    public var choices: [Choice]?
    public var min: Double?
    public var max: Double?
    public var step: Double?
    public var unit: String?
    public var placeholder: String?
    public var group: String?
    public var help: String?
    /// Condição simples para mostrar a opção nos Ajustes (todas as chaves devem bater).
    public var when: [String: WallpaperOptionValue]?

    public var id: String { key }

    public init(key: String, type: WallpaperOptionType, label: String, default: WallpaperOptionValue,
                choices: [Choice]? = nil, min: Double? = nil, max: Double? = nil, step: Double? = nil,
                unit: String? = nil, placeholder: String? = nil, group: String? = nil, help: String? = nil,
                when: [String: WallpaperOptionValue]? = nil) {
        self.key = key
        self.type = type
        self.label = label
        self.default = `default`
        self.choices = choices
        self.min = min
        self.max = max
        self.step = step
        self.unit = unit
        self.placeholder = placeholder
        self.group = group
        self.help = help
        self.when = when
    }

    /// Resolve o valor salvo para o tipo esperado (respeitando limites e escolhas válidas); senão devolve o padrão.
    public func resolve(_ value: WallpaperOptionValue?) -> WallpaperOptionValue {
        guard let value else { return self.default }
        switch (type, value) {
        case (.toggle, .bool), (.text, .string), (.color, .string), (.city, .city):
            return value
        case (.media, .list):
            return value
        case (.number, .number(let n)), (.range, .number(let n)):
            return .number(Swift.min(max ?? n, Swift.max(min ?? n, n)))
        case (.select, .string(let s)) where choices?.contains { $0.value == s } == true:
            return value
        case (.multiselect, .list(let items)):
            let valid = Set(choices?.map(\.value) ?? [])
            return .list(items.filter { valid.contains($0) })
        default:
            return self.default
        }
    }

    /// Indica se esta opção deve aparecer nos Ajustes dados os valores resolvidos atuais.
    public func isVisible(with values: [String: WallpaperOptionValue]) -> Bool {
        guard let when else { return true }
        return when.allSatisfy { key, expected in values[key] == expected }
    }
}

/// Manifesto validado pelo compilador (`DeskWidgetCompiler.compileWallpaper`).
public struct WallpaperManifest: Equatable {
    public var name: String
    public var description: String
    public var category: WallpaperCategory
    public var version: String
    public var icon: String
    public var author: String?
    public var github: String?
    public var network: Bool
    public var interactive: Bool
    public var capabilities: [WallpaperCapability]
    public var options: [WallpaperOptionSpec]
    /// Serve para a tela de bloqueio (foto parada como papel de parede do macOS); nil = não serve.
    public var lockScreen: WallpaperLockScreen?

    public var authorURL: URL? { GitHubProfile.url(from: github) }

    public var defaults: [String: WallpaperOptionValue] {
        Dictionary(uniqueKeysWithValues: options.map { ($0.key, $0.default) })
    }

    public func resolvedOptions(from saved: [String: WallpaperOptionValue]?) -> [String: WallpaperOptionValue] {
        var out: [String: WallpaperOptionValue] = [:]
        for spec in options {
            out[spec.key] = spec.resolve(saved?[spec.key])
        }
        return out
    }
}

extension WallpaperManifest: Decodable {
    private enum CodingKeys: String, CodingKey {
        case name, description, category, version, icon, author, github, network, interactive, capabilities, options, lockScreen
    }

    private struct RawOption: Decodable {
        var type: WallpaperOptionType
        var label: String
        var `default`: WallpaperOptionValue?
        var choices: [WallpaperOptionSpec.Choice]?
        var min: Double?
        var max: Double?
        var step: Double?
        var unit: String?
        var placeholder: String?
        var group: String?
        var help: String?
        var when: [String: WallpaperOptionValue]?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        category = try c.decodeIfPresent(WallpaperCategory.self, forKey: .category) ?? .ambient
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? "1.0"
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "photo"
        author = try c.decodeIfPresent(String.self, forKey: .author)
        github = try c.decodeIfPresent(String.self, forKey: .github)
        network = try c.decodeIfPresent(Bool.self, forKey: .network) ?? false
        interactive = try c.decodeIfPresent(Bool.self, forKey: .interactive) ?? false
        capabilities = try c.decodeIfPresent([WallpaperCapability].self, forKey: .capabilities) ?? []
        lockScreen = try? c.decodeIfPresent(WallpaperLockScreen.self, forKey: .lockScreen)

        let rawMap = try c.decodeIfPresent([String: RawOption].self, forKey: .options) ?? [:]
        options = rawMap.keys.sorted().compactMap { key in
            guard let raw = rawMap[key] else { return nil }
            let fallback: WallpaperOptionValue = raw.default ?? (raw.type == .city ? .null : .bool(false))
            return WallpaperOptionSpec(
                key: key,
                type: raw.type,
                label: raw.label,
                default: fallback,
                choices: raw.choices,
                min: raw.min,
                max: raw.max,
                step: raw.step,
                unit: raw.unit,
                placeholder: raw.placeholder,
                group: raw.group,
                help: raw.help,
                when: raw.when
            )
        }
    }

    /// Combina os padrões declarados no manifesto com os valores escolhidos pelo usuário.
    public func resolve(_ chosen: [String: WallpaperOptionValue]?) -> [String: WallpaperOptionValue] {
        var result: [String: WallpaperOptionValue] = [:]
        for spec in options {
            result[spec.key] = chosen?[spec.key] ?? spec.default
        }
        return result
    }

    /// Como `resolve`, com os endereços das fotos e dos vídeos no lugar dos caminhos.
    public func resolveForPage(_ chosen: [String: WallpaperOptionValue]?) -> [String: WallpaperOptionValue] {
        var result = resolve(chosen)
        for spec in options where spec.type == .media {
            result[spec.key] = .list(MediaFiles.expand(result[spec.key]?.list ?? []).map(MediaFiles.url))
        }
        return result
    }

    /// Opções da foto da tela de bloqueio: as do usuário com as de `lockScreen.options` por cima
    /// (ex.: sem relógio). Só chaves declaradas em `options` valem.
    public func resolveForLockScreen(_ chosen: [String: WallpaperOptionValue]?) -> [String: WallpaperOptionValue] {
        var result = resolve(chosen)
        for (key, value) in lockScreen?.options ?? [:] where result[key] != nil {
            result[key] = value
        }
        return result
    }
}

/// `"lockScreen"` no manifesto: o papel de parede serve para a tela de bloqueio e, nela, troca estas opções
/// (tirar o relógio, a data e o que muda a todo instante, que numa foto parada ficaria errado).
public struct WallpaperLockScreen: Codable, Equatable {
    public var options: [String: WallpaperOptionValue]

    public init(options: [String: WallpaperOptionValue] = [:]) {
        self.options = options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = (try? c.decodeIfPresent([String: WallpaperOptionValue].self, forKey: .options)) ?? [:]
    }
}

public struct CompiledWallpaper: Equatable {
    public var manifest: WallpaperManifest
    /// Corpo de função `(Vue, __deskweb__) => componente`
    public var code: String
    public var css: String
}

// MARK: - Compilador (Vue no JavaScriptCore)

/// Roda `DeskWidgetCompiler.compileWallpaper` de `widget-compiler.js` no JavaScriptCore.
public final class WallpaperCompiler {
    private let context: JSContext
    private let compileFunction: JSValue

    public init(script: String) throws {
        guard let context = JSContext() else {
            throw WidgetCompileError(message: String(localized: "JavaScriptCore indisponível", bundle: .ui))
        }
        var failure: String?
        context.exceptionHandler = { _, exception in failure = exception?.toString() }
        context.evaluateScript("var console = { log() {}, info() {}, warn() {}, error() {}, debug() {} };")
        context.evaluateScript(script)
        if let failure {
            throw WidgetCompileError(message: String(localized: "Compilador de widgets falhou ao carregar: \(failure)", bundle: .ui))
        }
        guard let function = context.objectForKeyedSubscript("DeskWidgetCompiler")?.objectForKeyedSubscript("compileWallpaper"),
              !function.isUndefined else {
            throw WidgetCompileError(message: String(localized: "Compilador de widgets inválido", bundle: .ui))
        }
        self.context = context
        self.compileFunction = function
    }

    public convenience init(contentsOf url: URL) throws {
        try self.init(script: try String(contentsOf: url, encoding: .utf8))
    }

    public func compile(_ source: String, filename: String) -> Result<CompiledWallpaper, WidgetCompileError> {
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
            return .success(CompiledWallpaper(manifest: manifest, code: code, css: result.css ?? ""))
        }
        return .failure(WidgetCompileError(message: result.message ?? String(localized: "Erro desconhecido", bundle: .ui), line: result.line))
    }

    private struct Output: Decodable {
        var ok: Bool
        var manifest: WallpaperManifest?
        var code: String?
        var css: String?
        var message: String?
        var line: Int?
    }
}

// MARK: - Biblioteca local (pasta de papéis de parede do usuário)

public struct LibraryWallpaper: Identifiable, Equatable {
    /// Nome-base do arquivo (sem `.wallpaper.vue`), ex.: "ceu-estacao".
    public var id: String
    public var file: URL
    public var result: Result<CompiledWallpaper, WidgetCompileError>

    public var fileName: String { file.lastPathComponent }
    public var compiled: CompiledWallpaper? { try? result.get() }
    public var error: WidgetCompileError? {
        if case .failure(let error) = result { return error }
        return nil
    }
    public var title: String { compiled?.manifest.name ?? id }
    public var symbol: String { compiled?.manifest.icon ?? "exclamationmark.triangle" }
}

/// Lê, compila e faz cache dos arquivos `.wallpaper.vue` na pasta do usuário.
public final class WallpaperLibrary {
    public static let fileExtension = "wallpaper.vue"

    /// Pasta padrão de papéis de parede do usuário (`~/Library/Application Support/DeskWeb/wallpapers`).
    public static var defaultFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("DeskWeb/wallpapers", isDirectory: true)
    }

    public let folder: URL
    private let compilerScript: URL?
    private let fileManager: FileManager
    private var compiler: WallpaperCompiler?
    private var compilerError: WidgetCompileError?
    private var cache: [URL: (stamp: Stamp, result: Result<CompiledWallpaper, WidgetCompileError>)] = [:]
    public private(set) var wallpapers: [LibraryWallpaper] = []

    private struct Stamp: Equatable {
        var modified: Date?
        var size: Int?
    }

    public init(folder: URL, compilerScript: URL?, fileManager: FileManager = .default) {
        self.folder = folder
        self.compilerScript = compilerScript
        self.fileManager = fileManager
    }

    public static func baseName(of file: URL) -> String {
        let name = file.lastPathComponent
        let suffix = ".\(fileExtension)"
        if name.lowercased().hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return file.deletingPathExtension().lastPathComponent
    }

    public func wallpaper(id: String) -> LibraryWallpaper? {
        wallpapers.first { $0.id == id }
    }

    public func compile(source: String, filename: String) -> Result<CompiledWallpaper, WidgetCompileError> {
        guard let compiler = ensureCompiler() else {
            return .failure(compilerError ?? WidgetCompileError(message: String(localized: "Compilador de widgets inválido", bundle: .ui)))
        }
        return compiler.compile(source, filename: filename)
    }

    @discardableResult
    public func reload() -> [LibraryWallpaper] {
        guard let urls = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else {
            wallpapers = []
            cache.removeAll()
            return wallpapers
        }
        let files = urls
            .filter { $0.lastPathComponent.lowercased().hasSuffix(".\(Self.fileExtension)") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        let active = Set(files)
        cache = cache.filter { active.contains($0.key) }

        wallpapers = files.map { url in
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let stamp = Stamp(modified: values?.contentModificationDate, size: values?.fileSize)
            if let hit = cache[url], hit.stamp == stamp {
                return LibraryWallpaper(id: Self.baseName(of: url), file: url, result: hit.result)
            }
            let result: Result<CompiledWallpaper, WidgetCompileError>
            if let source = try? String(contentsOf: url, encoding: .utf8) {
                result = compile(source: source, filename: url.lastPathComponent)
            } else {
                result = .failure(WidgetCompileError(message: "Não foi possível ler o arquivo"))
            }
            cache[url] = (stamp, result)
            return LibraryWallpaper(id: Self.baseName(of: url), file: url, result: result)
        }
        return wallpapers
    }

    private func ensureCompiler() -> WallpaperCompiler? {
        if let compiler { return compiler }
        if compilerError != nil { return nil }
        guard let compilerScript else {
            compilerError = WidgetCompileError(message: String(localized: "Compilador de widgets inválido", bundle: .ui))
            return nil
        }
        do {
            let loaded = try WallpaperCompiler(contentsOf: compilerScript)
            compiler = loaded
            return loaded
        } catch let error as WidgetCompileError {
            compilerError = error
            return nil
        } catch {
            compilerError = WidgetCompileError(message: error.localizedDescription)
            return nil
        }
    }
}
