import CommonCrypto
import CryptoKit
import Foundation

/// O arquivo `.deskwebbackup`: um ZIP com JSON e os arquivos das bibliotecas.
/// Com senha, o ZIP inteiro vai dentro de um envelope AES-256-GCM, com a chave derivada por PBKDF2-SHA256:
/// "DWBK" · versão (1 byte) · iterações (4, little-endian) · sal (16) · nonce, conteúdo e autenticação.
public enum BackupFile {
    public static let fileExtension = "deskwebbackup"
    public static let minimumPasswordLength = 8

    /// 2: com os registros dos widgets, que a 0.35.0 não conhece. Sem eles o arquivo continua 1 e abre nas versões antigas.
    static let formatVersion = 2
    static let defaultIterations: UInt32 = 600_000
    /// Teto ao ler: um arquivo adulterado não pode travar o app derivando a chave.
    private static let maxIterations: UInt32 = 10_000_000
    private static let magic = Data("DWBK".utf8)
    private static let envelopeVersion: UInt8 = 1
    private static let saltLength = 16
    private static let headerLength = 4 + 1 + 4 + saltLength

    private struct Manifest: Codable {
        var format: Int
        var appVersion: String
        var createdAt: Date
        var sections: [String]
    }

    private enum Path {
        static let manifest = "backup.json"
        static let profiles = "perfis.json"
        static let settings = "ajustes.json"
        static let accounts = "contas.json"
        static let records = "registros.json"
        static let widgets = "widgets"
        static let wallpapers = "papeis-de-parede"
        static let installs = "galeria.json"
    }

    // MARK: - Gravar

    /// `allowsPlainAccounts`: só para a cópia local do "Desfazer", que não sai do Mac.
    public static func encode(_ backup: Backup, password: String?, allowsPlainAccounts: Bool = false) throws -> Data {
        try encode(backup, password: password, allowsPlainAccounts: allowsPlainAccounts, iterations: defaultIterations)
    }

    static func encode(_ backup: Backup, password: String?, allowsPlainAccounts: Bool = false, iterations: UInt32) throws -> Data {
        let password = password.flatMap { $0.isEmpty ? nil : $0 }
        guard backup.accounts == nil || password != nil || allowsPlainAccounts else { throw BackupError.accountsNeedPassword }
        let zip = try ZipArchive.write(entries(of: backup))
        guard let password else { return zip }

        var header = magic
        header.append(envelopeVersion)
        header.append(le: iterations)
        let salt = Data((0..<saltLength).map { _ in UInt8.random(in: .min ... .max) }) // gerador do sistema (criptográfico)
        header.append(salt)
        let key = try deriveKey(password, salt: salt, iterations: iterations)
        guard let sealed = try AES.GCM.seal(zip, using: key, authenticating: header).combined else { throw BackupError.invalidFile }
        return header + sealed
    }

    /// Grava e confere: abre de novo com a mesma senha antes de tocar no disco (um backup anterior com o mesmo nome
    /// só é trocado por um que abre) e, depois, compara o que ficou no arquivo.
    public static func save(_ backup: Backup, password: String?, to url: URL) throws {
        let data = try encode(backup, password: password)
        guard try decode(data, password: password).sections == backup.sections else { throw BackupError.invalidFile }
        try data.write(to: url, options: .atomic)
        guard try Data(contentsOf: url) == data else { throw BackupError.invalidFile }
    }

    private static func entries(of backup: Backup) throws -> [ZipArchive.Entry] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let manifest = Manifest(format: backup.records == nil ? 1 : formatVersion, appVersion: backup.appVersion, createdAt: backup.createdAt,
                                sections: backup.sections.map(\.rawValue))
        var list = [ZipArchive.Entry(name: Path.manifest, data: try encoder.encode(manifest))]
        let plain = JSONEncoder() // o mesmo formato em que o app grava os ajustes
        if let value = backup.profiles { list.append(.init(name: Path.profiles, data: try plain.encode(value))) }
        if let value = backup.settings { list.append(.init(name: Path.settings, data: try plain.encode(value))) }
        if let value = backup.accounts { list.append(.init(name: Path.accounts, data: try plain.encode(value))) }
        if let value = backup.records { list.append(.init(name: Path.records, data: try plain.encode(value))) }
        for (folder, value) in [(Path.widgets, backup.widgets), (Path.wallpapers, backup.wallpapers)] {
            guard let value else { continue }
            list.append(.init(name: "\(folder)/\(Path.installs)", data: try plain.encode(value.installs)))
            for (name, data) in value.files.sorted(by: { $0.key < $1.key }) { list.append(.init(name: "\(folder)/\(name)", data: data)) }
        }
        return list
    }

    // MARK: - Ler

    public static func isEncrypted(_ data: Data) -> Bool { data.prefix(magic.count) == magic }

    public static func decode(_ data: Data, password: String? = nil) throws -> Backup {
        guard isEncrypted(data) else { return try decodeZip(data) }
        let data = Data(data)
        guard data.count > headerLength else { throw BackupError.invalidFile }
        guard data[4] == envelopeVersion else { throw BackupError.newerVersion }
        guard let password, !password.isEmpty else { throw BackupError.passwordRequired }
        guard let iterations = try? data.u32(5), (1...maxIterations).contains(iterations),
              let salt = try? data.slice(9, saltLength),
              let box = try? AES.GCM.SealedBox(combined: data.dropFirst(headerLength)) else { throw BackupError.invalidFile }
        let key = try deriveKey(password, salt: salt, iterations: iterations)
        guard let zip = try? AES.GCM.open(box, using: key, authenticating: data.prefix(headerLength)) else { throw BackupError.wrongPassword }
        return try decodeZip(zip)
    }

    private static func decodeZip(_ data: Data) throws -> Backup {
        guard let list = try? ZipArchive.read(data) else { throw BackupError.invalidFile }
        let files = Dictionary(list.map { ($0.name, $0.data) }, uniquingKeysWith: { first, _ in first })
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let raw = files[Path.manifest], let manifest = try? decoder.decode(Manifest.self, from: raw) else { throw BackupError.invalidFile }
        guard manifest.format <= formatVersion else { throw BackupError.newerVersion }

        var backup = Backup(appVersion: manifest.appVersion, createdAt: manifest.createdAt)
        backup.profiles = try value(BackupProfiles.self, files[Path.profiles])
        backup.settings = try value(BackupSettings.self, files[Path.settings])
        backup.accounts = try value([Account].self, files[Path.accounts])
        backup.records = try value([String: String].self, files[Path.records])
        // Um arquivo adulterado não troca o resto do que a página guarda.
        guard backup.records?.keys.allSatisfy({ $0.hasPrefix(WidgetRecords.prefix) }) != false else { throw BackupError.invalidFile }
        backup.widgets = try library(Path.widgets, extension: WidgetLibrary.fileExtension, in: files)
        backup.wallpapers = try library(Path.wallpapers, extension: WallpaperLibrary.fileExtension, in: files)
        // O que o manifesto promete tem que estar no arquivo.
        guard backup.sections.map(\.rawValue).sorted() == manifest.sections.sorted(), !backup.sections.isEmpty,
              backup.profiles?.profiles.isEmpty != true else { throw BackupError.invalidFile }
        return backup
    }

    private static func value<T: Decodable>(_ type: T.Type, _ data: Data?) throws -> T? {
        guard let data else { return nil }
        guard let decoded = try? JSONDecoder().decode(type, from: data) else { throw BackupError.invalidFile }
        return decoded
    }

    private static func library(_ folder: String, extension ext: String, in entries: [String: Data]) throws -> BackupFiles? {
        guard let installs = try value([GalleryInstall].self, entries["\(folder)/\(Path.installs)"]) else { return nil }
        var result = BackupFiles(installs: installs)
        for (path, data) in entries where path.hasPrefix("\(folder)/") && path != "\(folder)/\(Path.installs)" {
            let name = String(path.dropFirst(folder.count + 1))
            guard BackupFolder.isSafe(name, extension: ext) else { throw BackupError.invalidFile }
            result.files[name] = data
        }
        return result
    }

    private static func deriveKey(_ password: String, salt: Data, iterations: UInt32) throws -> SymmetricKey {
        // Mesmo texto digitado em teclados diferentes ("é" composto ou não) dá a mesma chave.
        let secret = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }
        var key = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.count, Array(salt), salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations, &key, key.count)
        guard status == kCCSuccess else { throw BackupError.invalidFile }
        return SymmetricKey(data: key)
    }
}
