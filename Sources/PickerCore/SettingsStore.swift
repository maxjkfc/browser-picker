import Foundation

public struct Settings: Codable, Equatable {
    /// host key (see `HostKey`) -> remembered choice
    public var rules: [String: Choice]
    /// bundle identifiers that must not appear in the picker
    public var hidden: [String]
    /// whether picks are recorded and repeated picks start opening links automatically
    public var learning: Bool

    public init(rules: [String: Choice] = [:], hidden: [String] = [], learning: Bool = true) {
        self.rules = rules
        self.hidden = hidden
        self.learning = learning
    }

    // Tolerate hand-edited files that omit a key.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rules = try c.decodeIfPresent([String: Choice].self, forKey: .rules) ?? [:]
        hidden = try c.decodeIfPresent([String].self, forKey: .hidden) ?? []
        learning = try c.decodeIfPresent(Bool.self, forKey: .learning) ?? true
    }
}

public final class SettingsStore {
    public private(set) var settings: Settings
    public let fileURL: URL

    public static var defaultFileURL: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BrowserPicker/settings.json")
    }

    /// Missing file = empty settings. A file that exists but cannot be decoded throws,
    /// so a typo never silently discards the user's rules.
    public init(fileURL: URL) throws {
        self.fileURL = fileURL
        if FileManager.default.fileExists(atPath: fileURL.path) {
            settings = try JSONDecoder().decode(Settings.self, from: Data(contentsOf: fileURL))
        } else {
            settings = Settings()
        }
    }

    /// Exact host first, then `*.parent.domain` patterns from the most to the least specific.
    public func choice(for host: String) -> Choice? {
        if let exact = settings.rules[host] { return exact }
        var labels = host.split(separator: ".")
        while labels.count > 1 {
            labels.removeFirst()
            if let wildcard = settings.rules["*." + labels.joined(separator: ".")] { return wildcard }
        }
        return nil
    }

    public func remember(_ choice: Choice, for host: String) throws {
        try update { $0.rules[host] = choice }
    }

    /// Applies `transform` to a copy, writes it atomically, and only then adopts it,
    /// so a failed write leaves memory and disk in agreement.
    public func update(_ transform: (inout Settings) -> Void) throws {
        var next = settings
        transform(&next)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(next)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        settings = next
    }
}
