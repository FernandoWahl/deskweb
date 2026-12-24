import Foundation

/// Elementos orbitais (TLE) de um satélite, para a página calcular onde ele está (ISS passando no céu).
/// Vêm do Celestrak; a página propaga a órbita com o satellite.js.
public struct OrbitElements: Codable, Equatable {
    public var name: String
    public var line1: String
    public var line2: String
    /// Quando o app buscou (a TLE perde precisão em alguns dias).
    public var fetched: Date

    public init(name: String, line1: String, line2: String, fetched: Date) {
        self.name = name
        self.line1 = line1
        self.line2 = line2
        self.fetched = fetched
    }

    enum CodingKeys: String, CodingKey { case name, line1, line2, fetched }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let text = try c.decode(String.self, forKey: .fetched)
        guard let fetched = ISO8601DateFormatter().date(from: text) else {
            throw DecodingError.dataCorruptedError(forKey: .fetched, in: c, debugDescription: "Data ISO 8601 inválida: \(text)")
        }
        self.init(name: try c.decode(String.self, forKey: .name), line1: try c.decode(String.self, forKey: .line1),
                  line2: try c.decode(String.self, forKey: .line2), fetched: fetched)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(line1, forKey: .line1)
        try c.encode(line2, forKey: .line2)
        try c.encode(ISO8601DateFormatter().string(from: fetched), forKey: .fetched)
    }
}

/// Celestrak: TLE da ISS (NORAD 25544). Pública, sem chave; a requisição não leva nada do usuário.
public enum Celestrak {
    public static let issURL = URL(string: "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=tle")!
    /// A órbita muda pouco de um dia para o outro: busca 2 vezes por dia.
    public static let refreshInterval: TimeInterval = 12 * 3600
    /// Depois disso a posição prevista erra demais: melhor não mostrar.
    public static let staleAfter: TimeInterval = 5 * 86400

    public enum ParseError: Error { case invalid }

    /// Lê o formato TLE de 3 linhas (nome, linha 1, linha 2). Confere o começo e o tamanho das linhas.
    public static func parse(_ data: Data, now: Date = Date()) throws -> OrbitElements {
        guard let text = String(data: data, encoding: .utf8) else { throw ParseError.invalid }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let i = lines.firstIndex(where: { $0.hasPrefix("1 ") }), i + 1 < lines.count,
              lines[i + 1].hasPrefix("2 "), lines[i].count >= 69, lines[i + 1].count >= 69
        else { throw ParseError.invalid }
        let name = i > 0 ? lines[i - 1] : "ISS"
        return OrbitElements(name: name, line1: lines[i], line2: lines[i + 1], fetched: now)
    }
}
