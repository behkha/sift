import AppKit
import SiftCore
import SwiftUI

/// The menu bar icon (with the Triage count) and its glass Triage panel.
/// A plain NSStatusItem + key-capable panel, so keys 1-5 / ↩ / ⌫ always reach the card
/// and `sift://triage` can open it from code (SwiftUI's MenuBarExtra allows neither).
@MainActor
final class StatusItemController: NSObject {
    static let shared = StatusItemController()
    private var item: NSStatusItem?
    private var panel: FloatingPanel?
    private var outsideClick: Any?
    private var resign: Any?
    private let size = NSSize(width: 392, height: 560)

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = item.button {
            b.image = Grain.menuBar
            b.imagePosition = .imageLeading
            b.target = self
            b.action = #selector(toggle)
        }
        self.item = item
        update(count: 0)
    }

    func update(count: Int) {
        guard let b = item?.button else { return }
        b.title = count > 0 ? " \(count)" : ""
        b.setAccessibilityLabel(count > 0 ? "Sift, \(count) to triage" : "Sift")
    }

    @objc func toggle() { panel?.isVisible == true ? close() : open() }

    func open() {
        let p = panel ?? makePanel()
        panel = p
        if let b = item?.button, let w = b.window {
            let r = w.convertToScreen(b.convert(b.bounds, to: nil))
            let screen = w.screen ?? NSScreen.main!
            // Centre under the icon, 6 pt below the menu bar, inside the screen. The panel has a 16 pt shadow margin.
            var x = r.midX - size.width / 2
            x = min(max(x, screen.visibleFrame.minX + 4), screen.visibleFrame.maxX - size.width - 4)
            // Panel top 8 pt under the menu bar (the window has a 16 pt shadow margin above the panel).
            let top = min(r.minY, screen.visibleFrame.maxY) - 8 + 16
            p.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: false)
        } else if let s = NSScreen.main {
            p.setFrame(NSRect(x: s.visibleFrame.maxX - size.width - 8, y: s.visibleFrame.maxY - size.height, width: size.width, height: size.height), display: false)
        }
        AppModel.shared.panelOpens += 1
        if !WindowOpener.quiet { NSApp.activate() }
        p.makeKeyAndOrderFront(nil)
        item?.button?.highlight(true)
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
    }

    func close() {
        if panel?.isVisible == true {
            // What was typed into "Why not?" stays.
            let m = AppModel.shared
            if m.whyNot.isEmpty { m.whyNotFocused = false } else { m.closeNote() }
        }
        panel?.orderOut(nil)
        item?.button?.highlight(false)
        if let m = outsideClick { NSEvent.removeMonitor(m); outsideClick = nil }
    }

    private func makePanel() -> FloatingPanel {
        let p = FloatingPanel(size: size)
        p.level = .popUpMenu
        let root = TriagePanel()
            .environment(AppModel.shared)
            .frame(width: size.width, height: size.height, alignment: .top)
        p.contentView = NSHostingView(rootView: root)
        p.onKey = { [weak self] e in
            if e.keyCode == 53 { self?.close(); return true } // esc
            return false
        }
        resign = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
        return p
    }
}
