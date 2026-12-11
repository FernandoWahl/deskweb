import Foundation

/// Versão no formato do GitHub Releases ("v0.13.0", "0.13", "1.0.0-beta.2").
public struct AppVersion: Comparable, CustomStringConvertible {
    public let parts: [Int]
    /// Sufixo de pré-lançamento ("beta.2"); uma versão com sufixo vem antes da mesma sem ele.
    public let prerelease: String?

    public init?(_ text: String) {
        var core = text.trimmingCharacters(in: .whitespaces)
        if core.first == "v" || core.first == "V" { core.removeFirst() }
        let split = core.split(separator: "-", maxSplits: 1).map(String.init)
        let numbers = (split.first ?? "").split(separator: ".").map { Int($0) }
        guard !numbers.isEmpty, numbers.count <= 4, numbers.allSatisfy({ $0 != nil }) else { return nil }
        parts = numbers.map { $0! }
        prerelease = split.count > 1 ? split[1] : nil
    }

    public var description: String { parts.map(String.init).joined(separator: ".") + (prerelease.map { "-\($0)" } ?? "") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        let count = max(a.parts.count, b.parts.count)
        for i in 0..<count {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        switch (a.prerelease, b.prerelease) {
        case (nil, nil), (nil, _?): return false
        case (_?, nil): return true
        case let (x?, y?): return x.compare(y, options: .numeric) == .orderedAscending
        }
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// Um release publicado no GitHub (resposta de /repos/<dono>/<repo>/releases/latest).
public struct GitHubRelease: Decodable, Equatable {
    public let tagName: String
    public let name: String?
    public let htmlURL: URL
    public let body: String?
    public let draft: Bool
    public let prerelease: Bool
    public let publishedAt: Date?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name", name, htmlURL = "html_url", body, draft, prerelease, publishedAt = "published_at"
    }

    public var version: AppVersion? { AppVersion(tagName) }

    public static func decode(_ data: Data) throws -> GitHubRelease {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GitHubRelease.self, from: data)
    }
}

public enum UpdatePolicy {
    /// Uma vez por dia basta: o GitHub limita a 60 consultas por hora sem login.
    public static let interval: TimeInterval = 24 * 60 * 60

    public static func latestURL(repository: String) -> URL? {
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")
    }

    /// O release é novo para quem roda `current`? Rascunho e pré-lançamento não contam.
    public static func isNewer(_ release: GitHubRelease, than current: String) -> Bool {
        guard !release.draft, !release.prerelease, let latest = release.version else { return false }
        guard let running = AppVersion(current) else { return true }
        return running < latest
    }

    public static func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval || lastCheck > now
    }
}
