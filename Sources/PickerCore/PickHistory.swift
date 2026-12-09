import Foundation

/// One choice a person made in the picker.
public struct Pick: Codable, Equatable {
    public let choice: Choice
    public let at: Date

    public init(choice: Choice, at: Date) {
        self.choice = choice
        self.at = at
    }
}

/// When repeated picks become an automatic decision.
public struct LearningPolicy: Equatable {
    /// Only the most recent picks per host count, so a changed habit takes over.
    public var window = 10
    /// A choice needs at least this many picks inside the window...
    public var minPicks = 3
    /// Minimum share of recent picks for the dominant choice.
    public var minShare = 0.8
    /// Hosts kept in total; the least recently picked are dropped first.
    public var maxHosts = 500

    public init() {}

    /// The choice that dominates `picks` (oldest first), or nil if none qualifies.
    public func dominantChoice(in picks: [Pick]) -> Choice? {
        let recent = picks.suffix(window)
        guard !recent.isEmpty else { return nil }
        var counts: [Choice: Int] = [:]
        for pick in recent { counts[pick.choice, default: 0] += 1 }
        guard let (choice, count) = counts.max(by: { $0.value < $1.value }),
              count >= minPicks,
              Double(count) / Double(recent.count) >= minShare else { return nil }
        // A tie at the top cannot reach minShare > 0.5, but stay explicit.
        guard counts.values.filter({ $0 == count }).count == 1 else { return nil }
        return choice
    }
}

/// A host with what was learned about it, for display.
public struct LearnedHost: Equatable {
    public let host: String
    public let choice: Choice
    public let count: Int
}

/// Per-host history of picker choices, kept in its own file next to settings.json.
/// Hosts only (no paths or queries); local only.
public final class HistoryStore {
    public let fileURL: URL
    public let policy: LearningPolicy
    private var hosts: [String: [Pick]]

    public static var defaultFileURL: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BrowserPicker/history.json")
    }

    private struct FileContents: Codable { var hosts: [String: [Pick]] }

    private static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Missing file = empty history. A file that exists but cannot be decoded throws,
    /// so a damaged history is reported instead of silently replaced.
    public init(fileURL: URL, policy: LearningPolicy = LearningPolicy()) throws {
        self.fileURL = fileURL
        self.policy = policy
        if FileManager.default.fileExists(atPath: fileURL.path) {
            hosts = try Self.makeDecoder().decode(FileContents.self, from: Data(contentsOf: fileURL)).hosts
        } else {
            hosts = [:]
        }
    }

    public func learnedChoice(for host: String) -> Choice? {
        hosts[host].flatMap { policy.dominantChoice(in: $0) }
    }

    public func record(_ choice: Choice, for host: String, at date: Date = Date()) throws {
        var next = hosts
        var picks = next[host] ?? []
        picks.append(Pick(choice: choice, at: date))
        next[host] = Array(picks.suffix(policy.window))
        if next.count > policy.maxHosts {
            let overflow = next.count - policy.maxHosts
            let stale = next.filter { $0.key != host }
                .sorted { ($0.value.last?.at ?? .distantPast) < ($1.value.last?.at ?? .distantPast) }
                .prefix(overflow).map(\.key)
            for key in stale { next[key] = nil }
        }
        try write(next)
    }

    public func forget(host: String) throws {
        var next = hosts
        next[host] = nil
        try write(next)
    }

    public func clear() throws {
        try write([:])
    }

    /// Hosts that currently have an automatic choice, most picked first.
    public func learnedHosts() -> [LearnedHost] {
        hosts.compactMap { host, picks in
            guard let choice = policy.dominantChoice(in: picks) else { return nil }
            return LearnedHost(host: host, choice: choice, count: picks.suffix(policy.window).filter { $0.choice == choice }.count)
        }
        .sorted { $0.count == $1.count ? $0.host < $1.host : $0.count > $1.count }
    }

    /// Number of hosts with any recorded pick, learned or not.
    public var hostCount: Int { hosts.count }

    private func write(_ next: [String: [Pick]]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(FileContents(hosts: next))
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        hosts = next
    }
}
