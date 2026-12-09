import AppKit
import SwiftUI
import PickerCore

struct RuleRow: Identifiable, Equatable {
    let id = UUID()
    var host: String
    var choice: Choice
}

/// Edits `settings.json`. Every valid change is written immediately; an invalid one
/// shows an error and is not written, so the file never holds a half-typed rule.
final class SettingsModel: ObservableObject {
    let entries: [Entry]
    let apps: [(id: String, name: String)]
    let warnings: [String]
    let fileURL: URL
    private let store: SettingsStore

    @Published var rows: [RuleRow] { didSet { save() } }
    @Published var hidden: Set<String> { didSet { save() } }
    @Published var error: String?

    init(store: SettingsStore) {
        self.store = store
        fileURL = store.fileURL
        let (entries, warnings) = Browsers.entries(hidden: [])
        self.entries = entries
        self.warnings = warnings
        var seen = Set<String>()
        apps = entries.compactMap { seen.insert($0.choice.bundleID).inserted ? ($0.choice.bundleID, $0.appName) : nil }
        rows = store.settings.rules.sorted { $0.key < $1.key }.map { RuleRow(host: $0.key, choice: $0.value) }
        hidden = Set(store.settings.hidden)
    }

    func addRow() {
        guard let first = entries.first else { return }
        rows.append(RuleRow(host: "", choice: first.choice))
    }

    /// Choices for one row's picker; a rule pointing at a browser or profile that is gone stays visible.
    func options(for row: RuleRow) -> [(choice: Choice, title: String)] {
        var list = entries.map { (choice: $0.choice, title: $0.title) }
        if !list.contains(where: { $0.choice == row.choice }) {
            let profile = row.choice.profileDir.map { " / \($0)" } ?? ""
            list.append((row.choice, "（找不到）\(row.choice.bundleID)\(profile)"))
        }
        return list
    }

    private func save() {
        var rules: [String: Choice] = [:]
        for row in rows {
            let raw = row.host.trimmingCharacters(in: .whitespaces)
            if raw.isEmpty { continue } // a freshly added row stays unsaved until it has a host
            guard let key = HostKey.normalize(pattern: raw) else {
                error = "網域格式不正確：\(raw)（尚未儲存）"
                return
            }
            if rules[key] != nil {
                error = "網域重複：\(key)（尚未儲存）"
                return
            }
            rules[key] = row.choice
        }
        do {
            try store.update { $0.rules = rules; $0.hidden = hidden.sorted() }
            error = nil
        } catch {
            self.error = "無法儲存：\(error)"
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("到 系統設定 → 桌面與 Dock → 預設網頁瀏覽器 選擇 BrowserPicker，點連結就會跳出選單。")
                .font(.callout)
                .foregroundStyle(.secondary)

            Text("規則").font(.headline).padding(.top, 4)
            Text("符合規則的連結不會跳選單，直接用指定的瀏覽器開啟。`github.com` 只比對該網域（含 www），`*.github.com` 比對所有子網域。")
                .font(.caption)
                .foregroundStyle(.secondary)

            List {
                ForEach($model.rows) { $row in
                    HStack {
                        TextField("網域，例如 github.com", text: $row.host)
                        Picker("", selection: $row.choice) {
                            ForEach(model.options(for: row), id: \.choice) { option in
                                Text(option.title).tag(option.choice)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 230)
                        Button {
                            model.rows.removeAll { $0.id == row.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("刪除這條規則")
                    }
                }
            }
            .frame(minHeight: 180)

            Button("新增規則") { model.addRow() }

            Divider()
            Text("從選單隱藏").font(.headline)
            ForEach(model.apps, id: \.id) { app in
                Toggle(app.name, isOn: Binding(
                    get: { model.hidden.contains(app.id) },
                    set: { hide in
                        if hide { model.hidden.insert(app.id) } else { model.hidden.remove(app.id) }
                    }))
            }

            if let error = model.error {
                Text(error).foregroundStyle(.red).font(.callout)
            }
            ForEach(model.warnings, id: \.self) { warning in
                Text("⚠︎ \(warning)").foregroundStyle(.orange).font(.caption)
            }

            HStack {
                Text(model.fileURL.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("在 Finder 顯示設定檔") {
                    if FileManager.default.fileExists(atPath: model.fileURL.path) {
                        NSWorkspace.shared.activateFileViewerSelecting([model.fileURL])
                    } else {
                        NSWorkspace.shared.open(model.fileURL.deletingLastPathComponent())
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 640)
    }
}

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    var onClose: () -> Void = {}
    var isOpen: Bool { window != nil }

    func show(store: SettingsStore) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let hosting = NSHostingView(rootView: SettingsView(model: SettingsModel(store: store)))
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "BrowserPicker 設定"
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.setContentSize(hosting.fittingSize)
        window.center()
        window.delegate = self
        self.window = window
        // A regular app gets a menu bar and keyboard focus; it goes back to accessory when closed.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        onClose()
    }
}
