import AppKit
import PickerCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let picker = PickerController()
    private var queue: [URL] = []
    private var busy = false
    private var receivedURL = false
    private var launched = false
    private var store: SettingsStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try SettingsStore(fileURL: SettingsStore.defaultFileURL)
        } catch {
            // Rules stay untouched on disk; this run works without rules and cannot remember.
            alert("無法讀取設定檔", "\(SettingsStore.defaultFileURL.path)\n\n\(error)")
        }
        launched = true
        // On a cold start the URL event can arrive before this point; it was queued, so run it now.
        if !queue.isEmpty { drain() }
        // Opened by hand rather than by a link: the URL event arrives right after launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            guard !receivedURL else { return }
            showUsage()
            NSApp.terminate(nil)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receivedURL = true
        queue.append(contentsOf: urls)
        if launched { drain() }
    }

    private func drain() {
        guard !busy else { return }
        guard !queue.isEmpty else { NSApp.terminate(nil); return }
        busy = true
        handle(queue.removeFirst()) { [self] in
            busy = false
            drain()
        }
    }

    private func handle(_ url: URL, done: @escaping () -> Void) {
        let host = HostKey.key(for: url)
        let (entries, warnings) = Browsers.entries(hidden: store?.settings.hidden ?? [])

        if let host, let choice = store?.choice(for: host),
           let entry = entries.first(where: { $0.choice == choice }) {
            launch(url, with: entry, done: done)
            return
        }
        guard !entries.isEmpty else {
            alert("找不到可用的瀏覽器", url.absoluteString)
            done()
            return
        }
        picker.present(url: url, host: host, entries: entries, warnings: warnings) { [self] result in
            guard let (entry, remember) = result else { done(); return }
            if remember, let host {
                do { try store?.remember(entry.choice, for: host) }
                catch { alert("無法儲存規則", "\(error)") }
            }
            launch(url, with: entry, done: done)
        }
    }

    private func launch(_ url: URL, with entry: Entry, done: @escaping () -> Void) {
        Browsers.open(url, with: entry) { [self] error in
            if let error { alert("無法開啟 \(entry.title)", "\(error.localizedDescription)\n\n\(url.absoluteString)") }
            done()
        }
    }

    private func showUsage() {
        let alert = NSAlert()
        alert.messageText = "BrowserPicker"
        alert.informativeText = "請在 系統設定 → 桌面與 Dock → 預設網頁瀏覽器 選擇 BrowserPicker，之後點連結就會跳出選單。\n\n設定檔：\(SettingsStore.defaultFileURL.path)"
        alert.addButton(withTitle: "好")
        alert.addButton(withTitle: "在 Finder 顯示設定檔")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            let file = SettingsStore.defaultFileURL
            if FileManager.default.fileExists(atPath: file.path) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                NSWorkspace.shared.open(file.deletingLastPathComponent())
            }
        }
    }

    private func alert(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
