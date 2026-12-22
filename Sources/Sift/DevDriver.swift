import AppKit
import SiftCore
import SwiftUI

/// `sift://debug?…`, only in the dev build (`scripts/package.sh debug --dev`, see `.claude/skills/verify`): puts the app in a
/// state a screenshot needs, without clicking. Each key is optional.
@MainActor
enum DevDriver {
    private static let keys: [String: (UInt16, String)] = ["down": (125, "\u{F701}"), "up": (126, "\u{F700}"), "return": (36, "\r"), "delete": (51, "\u{7F}"),
                                                           "escape": (53, "\u{1B}"), "tab": (48, "\t"), "space": (49, " ")]

    private static func press(_ w: NSWindow, _ p: String) {
        let list = keys[p].map { [$0] } ?? p.map { (0, String($0)) }
        for (code, chars) in list {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                            context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) { NSApp.sendEvent(e) }
            }
        }
    }

    private static func field(in v: NSView, _ at: NSPoint) -> NSView? {
        if v is NSTextField || v is NSTextView, v.convert(v.bounds, to: nil).insetBy(dx: -4, dy: -8).contains(at) { return v }
        return v.subviews.lazy.compactMap { field(in: $0, at) }.first
    }

    private static func click(_ w: NSWindow, _ x: Double, _ y: Double) {
        let at = NSPoint(x: x, y: w.frame.height - y)
        // The app stays in the background while it is driven, where a click only wakes a window: a field takes the focus directly.
        if let root = w.contentView, let f = field(in: root, at) { w.makeFirstResponder(f); return }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let e = NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) { NSApp.sendEvent(e) }
        }
    }

    static func run(_ q: [String: String]) {
        let model = AppModel.shared
        if let size = q["size"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
            let w = WindowOpener.shared.mainWindow
            var f = w.frame
            f.origin.y += f.height - size[1]
            f.size = NSSize(width: size[0], height: size[1])
            w.setFrame(f, display: true)
            WindowOpener.main()
        }
        if let n = q["screen"].flatMap(Int.init), NSScreen.screens.indices.contains(n) {
            // A Retina screen gives 2x screenshots for the README.
            let w = WindowOpener.shared.mainWindow
            let v = NSScreen.screens[n].visibleFrame
            w.setFrameOrigin(NSPoint(x: v.midX - w.frame.width / 2, y: v.midY - w.frame.height / 2))
        }
        if let a = q["appearance"].flatMap(Appearance.init(rawValue:)) {
            var s = model.settings
            s.appearance = a
            model.saveSettings(s)
        }
        if let m = q["maker"] {
            if m == "new", let name = q["name"] {
                // A filled-in new Intent, for screenshots: the icon as the name suggests.
                let icon = SymbolCatalog.suggest(for: name) ?? "star"
                model.makingIntent = IntentDraft(intent: Intent(id: "", name: name, icon: icon, color: .pink, left: .ask(30),
                                                                order: Int.max, about: q["about"] ?? "", start: q["start"] ?? ""), isNew: true)
            } else if m == "new" { model.newIntent() } else if m == "close" { model.makingIntent = nil } else if let i = model.intent(m) { model.editIntent(i) }
            WindowOpener.main()
        }
        if let id = q["chat"] {
            model.reveal(id)
            WindowOpener.main()
            if let text = q["say"] { ChatHub.shared.conversation(for: .item(id)).send(text) }
        }
        if let text = q["ask"] {
            let c = ChatHub.shared.conversation(for: .today)
            c.origin = "This month"
            model.libraryChat = .today
            WindowOpener.main()
            c.send(text)
        }
        if let r = q["recipe"] { if r == "new" { model.newRecipe() } else if let r = model.recipe(r) { model.editing = RecipeDraft(recipe: r, isNew: false) } }
        if q["key"] == "k" { model.focusComposer() }
        // Real key and mouse events, sent to this app's own window only: press=down|up|return|delete|escape|tab|space|<text>,
        // click=x,y (points from the window's top left), panel=1 for the menu bar panel or capture instead of the window.
        let target = q["panel"] != nil ? NSApp.windows.first { $0 is FloatingPanel && $0.isVisible && $0.isKeyWindow } ?? NSApp.windows.first { $0 is FloatingPanel && $0.isVisible } : WindowOpener.shared.mainWindow
        if let w = target {
            if let at = q["click"]?.split(separator: ",").compactMap({ Double($0) }), at.count == 2 { click(w, at[0], at[1]) }
            if let p = q["press"] { press(w, p) }
            // What VoiceOver would find in the window: role, label and value of every element, one per line.
            if q["ax"] != nil {
                NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
                var out: [String] = []
                func walk(_ e: Any, _ depth: Int) {
                    guard depth < 60, let a = e as? NSAccessibilityProtocol else { return }
                    let role = a.accessibilityRole()?.rawValue.replacingOccurrences(of: "AX", with: "") ?? ""
                    let old = e as? NSObject
                    let desc = old?.accessibilityAttributeValue(.description) as? String
                    let said = [a.accessibilityLabel() ?? desc, a.accessibilityTitle(), a.accessibilityValue().map { "\($0)" }].compactMap { $0 }.filter { !$0.isEmpty }
                    let kids = old?.accessibilityAttributeValue(.children) as? [Any] ?? a.accessibilityChildren() ?? []
                    if !said.isEmpty || kids.isEmpty { out.append("\(role): \(said.joined(separator: " | "))") }
                    for k in kids { walk(k, depth + 1) }
                }
                walk(w, 0)
                try? out.joined(separator: "\n").write(to: model.library.root.appendingPathComponent("driver.txt"), atomically: true, encoding: .utf8)
            }
            if q["who"] != nil {
                try? "\(w.firstResponder.map { String(describing: type(of: $0)).prefix(40) } ?? "none") key=\(w.isKeyWindow) active=\(NSApp.isActive)\n\(NSApp.windows.filter(\.isVisible).map { "\(type(of: $0)) \($0.frame) key=\($0.isKeyWindow)" }.joined(separator: "\n"))\n"
                    .write(to: model.library.root.appendingPathComponent("driver.txt"), atomically: true, encoding: .utf8)
            }
        }
        if let id = q["claudecode"], let item = model.item(id) { model.openInClaudeCode(item) }
        if q["stop"] != nil { ChatHub.shared.stopAll() }
        if let id = q["retry"] { ChatHub.shared.conversation(for: .item(id)).retry() }
        if let id = q["start"], let item = model.item(id) { model.startItem(item, in: q["here"] != nil ? model.items(for: model.section ?? .month) : nil); WindowOpener.main() }
        // Verdicts, drops and the month, as the pills and keys give them.
        if let id = q["verdict"], let item = model.item(id), let v = q["say"].flatMap(Verdict.init(rawValue:)) { model.give(item, v) }
        if let words = q["words"], let id = model.askingWords ?? model.undo?.whyNot, let item = model.item(id) {
            if model.askingWords != nil { model.words = words; model.finishWords() } else { model.whyNot = words; if q["leave"] == nil { model.closeNote() } }
        }
        if q["undo"] != nil { model.undoNote() }
        // The month as if it had turned: the state file says last month, and the app looks again.
        if q["nextmonth"] != nil { model.month.month = "2000-01"; model.refreshMonth() }
        if q["another"] != nil { model.anotherRetest() }
        if let l = q["firstday"] { model.leaveFirstDay(later: l == "later") }
        if let text = q["no"] { _ = Capture.no(text); model.reload() }
    }
}
