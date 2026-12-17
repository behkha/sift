import AppKit
import SiftCore
import SwiftUI

/// `sift://debug?…`, only in the dev build (`scripts/package.sh debug --dev`, see `.claude/skills/verify`): puts the app in a
/// state a screenshot needs, without clicking. Each key is optional.
@MainActor
enum DevDriver {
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
            c.origin = "Today"
            model.libraryChat = .today
            WindowOpener.main()
            c.send(text)
        }
        if q["key"] == "k" { model.focusComposer() }
        if let id = q["claudecode"], let item = model.item(id) { model.openInClaudeCode(item) }
        if q["stop"] != nil { ChatHub.shared.stopAll() }
        if let id = q["retry"] { ChatHub.shared.conversation(for: .item(id)).retry() }
        if let id = q["start"], let item = model.item(id) { model.startItem(item); WindowOpener.main() }
    }
}
