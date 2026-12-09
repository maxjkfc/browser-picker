import Foundation

/// A browser (and optionally a Chromium profile directory) a link can be opened with.
public struct Choice: Codable, Equatable, Hashable {
    public let bundleID: String
    public let profileDir: String?

    public init(bundleID: String, profileDir: String? = nil) {
        self.bundleID = bundleID
        self.profileDir = profileDir
    }
}

public enum HostKey {
    /// Normalised host used as the rule key: lowercased, no trailing dot, no leading `www.`.
    /// Returns nil for anything that is not an http(s) URL with a host.
    public static func key(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased() else { return nil }
        while host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host.isEmpty ? nil : host
    }

    /// Normalises a rule typed by the user: accepts a pasted URL, lowercases, drops `www.`,
    /// keeps an optional leading `*.` (subdomain wildcard). Returns nil if it is not a hostname.
    public static func normalize(pattern raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.contains("://") {
            guard let host = URL(string: s)?.host else { return nil }
            s = host
        }
        var wildcard = false
        if s.hasPrefix("*.") { wildcard = true; s.removeFirst(2) }
        while s.hasSuffix(".") { s.removeLast() }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        guard !s.isEmpty, s.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }) else { return nil }
        return wildcard ? "*." + s : s
    }
}
