import AppKit
import PickerCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let picker = PickerController()
    private let settingsWindow = SettingsWindowController()
    private var queue: [URL] = []
    private var busy = false
    private var receivedURL = false
    private var launched = false
    private var store: SettingsStore?
    private var history: HistoryStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try SettingsStore(fileURL: SettingsStore.defaultFileURL)
        } catch {
            // Rules stay untouched on disk; this run works without rules and cannot remember.
            alert("無法讀取設定檔", "\(SettingsStore.defaultFileURL.path)\n\n\(error)")
        }
        do {
            history = try HistoryStore(fileURL: HistoryStore.defaultFileURL)
        } catch {
            alert("無法讀取學習紀錄", "\(HistoryStore.defaultFileURL.path)\n\n\(error)\n\n本次啟動將停用學習，不會覆寫原檔。")
        }
        launched = true
        settingsWindow.onClose = { [self] in
            if busy || !queue.isEmpty { NSApp.setActivationPolicy(.accessory) } else { NSApp.terminate(nil) }
        }
        // On a cold start the URL event can arrive before this point; it was queued, so run it now.
        if !queue.isEmpty { drain() }
        // Opened by hand rather than by a link: the URL event arrives right after launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            guard !receivedURL else { return }
            openSettings()
        }
    }

    /// Launching the app again while it runs (Spotlight, Raycast, Finder) opens the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receivedURL = true
        queue.append(contentsOf: urls)
        if launched { drain() }
    }

    private func drain() {
        guard !busy else { return }
        guard !queue.isEmpty else {
            if !settingsWindow.isOpen { NSApp.terminate(nil) }
            return
        }
        busy = true
        handle(queue.removeFirst()) { [self] in
            busy = false
            drain()
        }
    }

    private func handle(_ url: URL, done: @escaping () -> Void) {
        let host = HostKey.key(for: url)
        let (entries, warnings) = Browsers.entries(hidden: store?.settings.hidden ?? [])

        let forcePicker = NSEvent.modifierFlags.contains(.shift)
        if !forcePicker, let host {
            if let choice = store?.choice(for: host),
               let entry = entries.first(where: { $0.choice == choice }) {
                launch(url, with: entry, done: done)
                return
            }
            if store?.settings.learning == true,
               let choice = history?.learnedChoice(for: host),
               let entry = entries.first(where: { $0.choice == choice }) {
                launch(url, with: entry, done: done)
                return
            }
        }
        guard !entries.isEmpty else {
            alert("找不到可用的瀏覽器", url.absoluteString)
            done()
            return
        }
        picker.present(url: url, host: host, entries: entries, warnings: warnings,
                       learning: store?.settings.learning == true && history != nil) { [self] result in
            guard let (entry, remember) = result else { done(); return }
            if let host, store?.settings.learning == true, let history {
                do { try history.record(entry.choice, for: host) }
                catch { alert("無法儲存學習紀錄", error.localizedDescription) }
            }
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

    private func openSettings() {
        // Without a readable settings file there is nothing to edit; the alert already explained why.
        guard let store else { NSApp.terminate(nil); return }
        settingsWindow.show(store: store, history: history)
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
