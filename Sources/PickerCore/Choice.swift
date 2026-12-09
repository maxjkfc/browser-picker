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
}
