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
    private let history: HistoryStore?

    @Published var rows: [RuleRow] { didSet { save() } }
    @Published var hidden: Set<String> { didSet { save() } }
    @Published var error: String?
    @Published private(set) var learning: Bool
    @Published private(set) var learned: [LearnedHost] = []
    @Published private(set) var historyHostCount = 0

    init(store: SettingsStore, history: HistoryStore? = nil) {
        self.store = store
        fileURL = store.fileURL
        let (entries, warnings) = Browsers.entries(hidden: [])
        self.entries = entries
        self.warnings = warnings
        var seen = Set<String>()
        apps = entries.compactMap { seen.insert($0.choice.bundleID).inserted ? ($0.choice.bundleID, $0.appName) : nil }
        rows = store.settings.rules.sorted { $0.key < $1.key }.map { RuleRow(host: $0.key, choice: $0.value) }
        hidden = Set(store.settings.hidden)
        learning = store.settings.learning
        self.history = history
        learned = history?.learnedHosts() ?? []
        historyHostCount = history?.hostCount ?? 0
    }

    func addRow() {
        guard let first = entries.first else { return }
        rows.append(RuleRow(host: "", choice: first.choice))
    }

    /// Display name for a choice; one pointing at a browser or profile that is gone says so.
    func title(for choice: Choice) -> String {
        if let entry = entries.first(where: { $0.choice == choice }) { return entry.title }
        let profile = choice.profileDir.map { " / \($0)" } ?? ""
        return "（找不到）\(choice.bundleID)\(profile)"
    }

    /// Choices for one row's picker; a rule pointing at a browser or profile that is gone stays visible.
    func options(for row: RuleRow) -> [(choice: Choice, title: String)] {
        var list = entries.map { (choice: $0.choice, title: $0.title) }
        if !list.contains(where: { $0.choice == row.choice }) {
            list.append((row.choice, title(for: row.choice)))
        }
        return list
    }

    var hasHistory: Bool { history != nil }

    func setLearning(_ on: Bool) {
        do {
            try store.update { $0.learning = on }
            learning = on
            error = nil
        } catch {
            self.error = "無法儲存：\(error)"
        }
    }

    /// True if a rule for this exact host and choice already exists, so promoting would change nothing.
    func hasRule(for item: LearnedHost) -> Bool {
        rows.contains { HostKey.normalize(pattern: $0.host) == item.host && $0.choice == item.choice }
    }

    /// Turns a learned host into a permanent rule; an existing rule for the host takes the learned choice.
    func promote(_ item: LearnedHost) {
        if let index = rows.firstIndex(where: { HostKey.normalize(pattern: $0.host) == item.host }) {
            rows[index].choice = item.choice
        } else {
            rows.append(RuleRow(host: item.host, choice: item.choice))
        }
    }

    func forget(_ host: String) {
        mutateHistory { try $0.forget(host: host) }
    }

    func clearHistory() {
        mutateHistory { try $0.clear() }
    }

    private func mutateHistory(_ change: (HistoryStore) throws -> Void) {
        guard let history else { return }
        do {
            try change(history)
            error = nil
        } catch {
            self.error = "無法更新學習紀錄：\(error)"
        }
        refreshHistory()
    }

    private func refreshHistory() {
        learned = history?.learnedHosts() ?? []
        historyHostCount = history?.hostCount ?? 0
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
    @State private var confirmClear = false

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

            Divider()
            Text("自動學習").font(.headline)
            Toggle("記住我的選擇，常用的連結自動開啟", isOn: Binding(
                get: { model.learning },
                set: { model.setLearning($0) }))
            Text("只記錄網域（不含路徑與參數），僅存在這台電腦。同一網域最近 10 次中有 3 次以上、且占八成以上選同一個瀏覽器時，就不再跳選單；之後選了別的瀏覽器會暫停自動開啟。")
                .font(.caption)
                .foregroundStyle(.secondary)
            if model.hasHistory {
                if model.learned.isEmpty {
                    Text("目前沒有自動開啟的網域。").font(.caption).foregroundStyle(.secondary)
                } else {
                    List {
                        ForEach(model.learned, id: \.host) { item in
                            HStack {
                                Text(item.host)
                                Spacer()
                                Text("\(model.title(for: item.choice))（\(item.count) 次）")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Button("設為規則") { model.promote(item) }
                                    .disabled(model.hasRule(for: item))
                                    .help(model.hasRule(for: item) ? "已經有這個網域的規則" : "把這個網域加入上方的規則，永久使用這個瀏覽器")
                                Button {
                                    model.forget(item.host)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                }
                                .buttonStyle(.borderless)
                                .help("忘記這個網域，下次重新跳出選單")
                            }
                        }
                    }
                    .frame(minHeight: 90, maxHeight: 140)
                }
                HStack {
                    Text("已記錄 \(model.historyHostCount) 個網域").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("清除所有學習紀錄…") { confirmClear = true }
                        .disabled(model.historyHostCount == 0)
                }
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
        .confirmationDialog("清除所有學習紀錄？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { model.clearHistory() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("所有網域的選擇紀錄會被刪除，自動開啟的連結之後會重新跳出選單。你設定的規則不受影響。")
        }
    }
}

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    var onClose: () -> Void = {}
    var isOpen: Bool { window != nil }

    func show(store: SettingsStore, history: HistoryStore? = nil) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let hosting = NSHostingView(rootView: SettingsView(model: SettingsModel(store: store, history: history)))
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
