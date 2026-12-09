import Foundation

public struct Profile: Equatable {
    public let dir: String
    public let name: String

    public init(dir: String, name: String) {
        self.dir = dir
        self.name = name
    }
}

public enum ChromiumProfiles {
    /// bundle id -> data directory under ~/Library/Application Support
    public static let supportDirs: [String: String] = [
        "com.google.Chrome": "Google/Chrome",
        "com.brave.Browser": "BraveSoftware/Brave-Browser",
        "com.microsoft.edgemac": "Microsoft Edge",
        "org.chromium.Chromium": "Chromium",
        "com.vivaldi.Vivaldi": "Vivaldi",
    ]

    private struct LocalState: Decodable {
        struct Profiles: Decodable {
            struct Info: Decodable { let name: String? }
            let info_cache: [String: Info]?
        }
        let profile: Profiles?
    }

    /// Profiles listed in a Chromium `Local State` file, `Default` first, then natural order.
    public static func parse(localState: Data) throws -> [Profile] {
        let state = try JSONDecoder().decode(LocalState.self, from: localState)
        let cache = state.profile?.info_cache ?? [:]
        return cache
            .map { Profile(dir: $0.key, name: $0.value.name ?? $0.key) }
            .sorted { a, b in
                if (a.dir == "Default") != (b.dir == "Default") { return a.dir == "Default" }
                return a.dir.localizedStandardCompare(b.dir) == .orderedAscending
            }
    }

    /// Profiles of a Chromium-family browser; empty for other browsers or one that never ran.
    /// Throws if the file exists but cannot be read or parsed.
    public static func profiles(bundleID: String, appSupport: URL) throws -> [Profile] {
        guard let dir = supportDirs[bundleID] else { return [] }
        let file = appSupport.appendingPathComponent(dir).appendingPathComponent("Local State")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try parse(localState: Data(contentsOf: file))
    }

    /// Arguments for a *new* instance of the browser. Chromium forwards them to the running
    /// instance and exits, which is how a URL gets opened in a specific profile.
    public static func launchArguments(profileDir: String, url: URL) -> [String] {
        ["--profile-directory=\(profileDir)", url.absoluteString]
    }
}
