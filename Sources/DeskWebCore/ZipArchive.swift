import Foundation

/// ZIP mínimo, em memória e sem compressão ("stored"): só o que o arquivo de backup precisa.
/// Em memória de propósito: as chaves das contas nunca passam por um arquivo temporário.
public enum ZipArchive {
    public struct Entry: Equatable {
        public var name: String
        public var data: Data

        public init(name: String, data: Data) {
            self.name = name
            self.data = data
        }
    }

    public enum ZipError: Error, Equatable {
        case tooLarge
        case invalid
    }

    static let localSignature: UInt32 = 0x0403_4B50
    private static let centralSignature: UInt32 = 0x0201_4B50
    private static let endSignature: UInt32 = 0x0605_4B50
    private static let endSize = 22
    /// Nomes em UTF-8 (bit 11).
    private static let utf8Flag: UInt16 = 0x0800
    /// 1º de janeiro de 1980, a menor data do formato: a data real fica no manifesto do backup.
    private static let dosDate: UInt16 = 0x0021

    public static func write(_ entries: [Entry]) throws -> Data {
        guard entries.count < Int(UInt16.max) else { throw ZipError.tooLarge }
        var body = Data(), central = Data()
        for entry in entries {
            let name = Data(entry.name.utf8)
            guard name.count < Int(UInt16.max), entry.data.count < Int(UInt32.max),
                  body.count < Int(UInt32.max) else { throw ZipError.tooLarge }
            let offset = UInt32(body.count)
            var shared = Data() // campos iguais no cabeçalho local e no central
            shared.append(le: UInt16(20))
            shared.append(le: utf8Flag)
            shared.append(le: UInt16(0)) // sem compressão
            shared.append(le: UInt16(0))
            shared.append(le: dosDate)
            shared.append(le: crc32(entry.data))
            shared.append(le: UInt32(entry.data.count))
            shared.append(le: UInt32(entry.data.count))
            shared.append(le: UInt16(name.count))
            shared.append(le: UInt16(0))

            body.append(le: localSignature)
            body.append(shared)
            body.append(name)
            body.append(entry.data)

            central.append(le: centralSignature)
            central.append(le: UInt16(20))
            central.append(shared)
            central.append(Data(count: 10)) // comentário, disco e atributos
            central.append(le: offset)
            central.append(name)
        }
        guard body.count + central.count < Int(UInt32.max) else { throw ZipError.tooLarge }
        var result = body
        result.append(central)
        result.append(le: endSignature)
        result.append(Data(count: 4))
        result.append(le: UInt16(entries.count))
        result.append(le: UInt16(entries.count))
        result.append(le: UInt32(central.count))
        result.append(le: UInt32(body.count))
        result.append(le: UInt16(0))
        return result
    }

    /// Lê um ZIP gravado por `write`. Qualquer medida fora do arquivo, ou CRC errado, é `invalid`.
    public static func read(_ data: Data) throws -> [Entry] {
        let data = Data(data) // índices a partir de zero
        guard data.count >= endSize else { throw ZipError.invalid }
        let end = data.count - endSize
        guard try data.u32(end) == endSignature else { throw ZipError.invalid }
        let count = Int(try data.u16(end + 10))
        var cursor = Int(try data.u32(end + 16))
        var entries: [Entry] = []
        for _ in 0..<count {
            guard try data.u32(cursor) == centralSignature, try data.u16(cursor + 10) == 0 else { throw ZipError.invalid }
            let crc = try data.u32(cursor + 16)
            let size = Int(try data.u32(cursor + 24))
            let nameLength = Int(try data.u16(cursor + 28))
            let skipped = Int(try data.u16(cursor + 30)) + Int(try data.u16(cursor + 32))
            let offset = Int(try data.u32(cursor + 42))
            guard let name = String(data: try data.slice(cursor + 46, nameLength), encoding: .utf8),
                  try data.u32(offset) == localSignature else { throw ZipError.invalid }
            let start = offset + 30 + Int(try data.u16(offset + 26)) + Int(try data.u16(offset + 28))
            let content = try data.slice(start, size)
            guard crc32(content) == crc else { throw ZipError.invalid }
            entries.append(Entry(name: name, data: content))
            cursor += 46 + nameLength + skipped
        }
        return entries
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    }

    static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { crcTable[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
    }
}

extension Data {
    mutating func append<T: FixedWidthInteger>(le value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    func slice(_ start: Int, _ length: Int) throws -> Data {
        guard start >= 0, length >= 0, start <= count, length <= count - start else { throw ZipArchive.ZipError.invalid }
        return Data(self[(startIndex + start)..<(startIndex + start + length)])
    }

    func u16(_ offset: Int) throws -> UInt16 {
        try slice(offset, 2).reversed().reduce(0) { $0 << 8 | UInt16($1) }
    }

    func u32(_ offset: Int) throws -> UInt32 {
        try slice(offset, 4).reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }
}
