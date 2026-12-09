import Foundation

public struct Settings: Codable, Equatable {
    /// host key (see `HostKey`) -> remembered choice
    public var rules: [String: Choice]
    /// bundle identifiers that must not appear in the picker
    public var hidden: [String]

    public init(rules: [String: Choice] = [:], hidden: [String] = []) {
        self.rules = rules
        self.hidden = hidden
    }

    // Tolerate hand-edited files that omit a key.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rules = try c.decodeIfPresent([String: Choice].self, forKey: .rules) ?? [:]
        hidden = try c.decodeIfPresent([String].self, forKey: .hidden) ?? []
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

    public func choice(for host: String) -> Choice? {
        settings.rules[host]
    }

    public func remember(_ choice: Choice, for host: String) throws {
        var next = settings
        next.rules[host] = choice
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(next)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        settings = next
    }
}
