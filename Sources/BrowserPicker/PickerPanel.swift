import AppKit
import SwiftUI

final class PickerModel: ObservableObject {
    let url: URL
    let host: String?
    let entries: [Entry]
    let warnings: [String]
    let learning: Bool
    @Published var selected = 0
    var onChoose: (Entry, Bool) -> Void = { _, _ in }

    init(url: URL, host: String?, entries: [Entry], warnings: [String], learning: Bool) {
        self.url = url
        self.host = host
        self.entries = entries
        self.warnings = warnings
        self.learning = learning
    }

    func choose(_ index: Int, remember: Bool) {
        guard entries.indices.contains(index) else { return }
        onChoose(entries[index], remember && host != nil)
    }
}

private struct PickerView: View {
    @ObservedObject var model: PickerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.host ?? model.url.absoluteString)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
            ForEach(Array(model.entries.enumerated()), id: \.offset) { index, entry in
                HStack(spacing: 8) {
                    Image(nsImage: entry.icon).resizable().frame(width: 20, height: 20)
                    Text(entry.title).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(shortcut(index)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(index == model.selected ? Color.accentColor.opacity(0.25) : .clear))
                .contentShape(Rectangle())
                .onHover { if $0 { model.selected = index } }
                .onTapGesture {
                    model.choose(index, remember: NSEvent.modifierFlags.contains(.option))
                }
            }
            if model.host != nil {
                Text("⌥ + 選擇：記住此網域")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
            }
            if model.learning && model.host != nil {
                Text("學習選擇：至少 3 次且一致率達 80% 時自動開啟；按住 ⇧ 點連結可重選")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
            }
            ForEach(model.warnings, id: \.self) { warning in
                Text("⚠︎ \(warning)")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
            }
        }
        .padding(8)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
    }

    private func shortcut(_ index: Int) -> String {
        switch index {
        case 0..<9: return String(index + 1)
        case 9: return "0"
        default: return ""
        }
    }
}

private final class PickerPanel: NSPanel {
    var model: PickerModel!
    var onCancel: () -> Void = {}

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        let remember = event.modifierFlags.contains(.option)
        switch event.keyCode {
        case 53: onCancel()
        case 36, 76: model.choose(model.selected, remember: remember)
        case 125: model.selected = min(model.selected + 1, model.entries.count - 1)
        case 126: model.selected = max(model.selected - 1, 0)
        default:
            if let digit = event.charactersIgnoringModifiers?.first?.wholeNumberValue {
                model.choose(digit == 0 ? 9 : digit - 1, remember: remember)
            } else {
                NSSound.beep()
            }
        }
    }
}

final class PickerController: NSObject, NSWindowDelegate {
    private var panel: PickerPanel?
    private var completion: (((entry: Entry, remember: Bool)?) -> Void)?
    private var wasKey = false
    private var activationObserver: NSObjectProtocol?

    /// Shows the picker next to the mouse. `completion` gets the chosen entry, or nil if dismissed.
    func present(url: URL, host: String?, entries: [Entry], warnings: [String], learning: Bool,
                 completion: @escaping ((entry: Entry, remember: Bool)?) -> Void) {
        let model = PickerModel(url: url, host: host, entries: entries, warnings: warnings, learning: learning)
        model.onChoose = { [weak self] entry, remember in self?.end((entry, remember)) }

        let panel = PickerPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.model = model
        panel.onCancel = { [weak self] in self?.end(nil) }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false

        let hosting = NSHostingView(rootView: PickerView(model: model))
        let size = hosting.fittingSize
        panel.contentView = hosting
        panel.setContentSize(size)
        panel.setFrameOrigin(origin(for: size))

        self.panel = panel
        self.completion = completion
        wasKey = false
        panel.delegate = self
        // Activation is asynchronous (cold start): take key status as soon as we are active.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak panel] _ in panel?.makeKeyAndOrderFront(nil) }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        wasKey = true
    }

    /// Dismiss when focus moves elsewhere, but only after the panel actually had focus.
    func windowDidResignKey(_ notification: Notification) {
        if wasKey { end(nil) }
    }

    private func end(_ result: (entry: Entry, remember: Bool)?) {
        guard let panel, let completion else { return }
        self.panel = nil
        self.completion = nil
        if let observer = activationObserver { NotificationCenter.default.removeObserver(observer) }
        activationObserver = nil
        panel.delegate = nil
        panel.orderOut(nil)
        completion(result)
    }

    private func origin(for size: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height - 12)
        if let vf = screen?.visibleFrame {
            origin.x = min(max(origin.x, vf.minX), vf.maxX - size.width)
            origin.y = min(max(origin.y, vf.minY), vf.maxY - size.height)
        }
        return origin
    }
}
