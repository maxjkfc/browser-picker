import AppKit
import PickerCore

struct Entry {
    let appURL: URL
    let appName: String
    let title: String
    let icon: NSImage
    let choice: Choice
}

enum Browsers {
    /// Every app that declares it can open https links (minus this app and hidden ones),
    /// expanded to one entry per profile for Chromium browsers with several profiles.
    /// `warnings` lists browsers whose profile list could not be read.
    static func entries(hidden: [String]) -> (entries: [Entry], warnings: [String]) {
        let probe = URL(string: "https://example.com")!
        let own = Bundle.main.bundleIdentifier
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        var seen = Set<String>()
        var apps: [(name: String, id: String, url: URL)] = []
        for url in NSWorkspace.shared.urlsForApplications(toOpen: probe) {
            guard let id = Bundle(url: url)?.bundleIdentifier, id != own,
                  !hidden.contains(id), seen.insert(id).inserted else { continue }
            apps.append((url.deletingPathExtension().lastPathComponent, id, url))
        }
        apps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        var result: [Entry] = []
        var warnings: [String] = []
        for app in apps {
            let icon = NSWorkspace.shared.icon(forFile: app.url.path)
            var profiles: [Profile] = []
            do {
                profiles = try ChromiumProfiles.profiles(bundleID: app.id, appSupport: appSupport)
            } catch {
                // The browser is still listed, just without per-profile entries.
                FileHandle.standardError.write(Data("profiles for \(app.id): \(error)\n".utf8))
                warnings.append("\(app.name)：讀不到 profile 清單（需在隱私權設定允許）")
            }
            if profiles.count > 1 {
                for p in profiles {
                    result.append(Entry(appURL: app.url, appName: app.name, title: "\(app.name) — \(p.name)",
                                        icon: icon, choice: Choice(bundleID: app.id, profileDir: p.dir)))
                }
            } else {
                result.append(Entry(appURL: app.url, appName: app.name, title: app.name, icon: icon,
                                    choice: Choice(bundleID: app.id)))
            }
        }
        return (result, warnings)
    }

    static func open(_ url: URL, with entry: Entry, completion: @escaping (Error?) -> Void) {
        let config = NSWorkspace.OpenConfiguration()
        if let dir = entry.choice.profileDir {
            config.createsNewApplicationInstance = true
            config.arguments = ChromiumProfiles.launchArguments(profileDir: dir, url: url)
            NSWorkspace.shared.openApplication(at: entry.appURL, configuration: config) { _, error in
                DispatchQueue.main.async { completion(error) }
            }
        } else {
            NSWorkspace.shared.open([url], withApplicationAt: entry.appURL, configuration: config) { _, error in
                DispatchQueue.main.async { completion(error) }
            }
        }
    }
}
