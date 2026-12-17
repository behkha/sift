import AppKit
import SiftCore
import SwiftUI

/// An Intent's icon: an SF Symbol by name, or one emoji drawn as text.
struct IntentGlyph: View {
    let icon: String
    var size: CGFloat? = nil
    var weight: Font.Weight = .regular

    var body: some View {
        if Intent.isEmoji(icon) {
            Text(icon).font(.system(size: (size ?? 13) * 0.92))
        } else if let size {
            Image(systemName: Self.known(icon) ? icon : "circle").font(.system(size: size, weight: weight))
        } else {
            Image(systemName: Self.known(icon) ? icon : "circle")
        }
    }

    /// A name the system has a symbol for: a hand-edited file may name one that does not exist.
    static func known(_ name: String) -> Bool { NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil }
}

/// The coloured tile (SideList.dc.html): a rounded square in the Intent's colour, its glyph in the contrasting ink.
struct IntentTile: View {
    let intent: Intent?
    var size: CGFloat = 20

    var body: some View {
        let c = intent?.color ?? .gray
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Palette.tint(c))
            .frame(width: size, height: size)
            .overlay {
                IntentGlyph(icon: intent?.icon ?? "questionmark", size: size * 0.6, weight: .semibold)
                    .foregroundStyle(Palette.ink(on: c))
            }
            .accessibilityHidden(true)
    }
}

/// An Intent being made or changed in the maker.
struct IntentDraft: Identifiable {
    var intent: Intent
    var isNew: Bool
    let id = UUID()
}

// MARK: Making, changing, ordering and deleting Intents

extension AppModel {
    /// The maker for a new Intent: a random colour, the name empty, the icon following the name.
    func newIntent() {
        // A colour no Intent has yet, while one is free.
        let used = Set(intents.map(\.color))
        let c = IntentColor.allCases.filter { !used.contains($0) }.randomElement() ?? IntentColor.allCases.randomElement() ?? .blue
        let icon = SymbolCatalog.available.randomElement()?.name ?? "star"
        makingIntent = IntentDraft(intent: Intent(id: "", name: "", icon: icon, color: c, order: Int.max, about: ""), isNew: true)
    }

    func editIntent(_ i: Intent) { makingIntent = IntentDraft(intent: i, isNew: false) }

    /// Writes an Intent made or changed in the maker. A new one gets a free id and the last place.
    func save(_ intent: Intent, isNew: Bool) {
        var i = intent
        i.name = i.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            i.id = library.newIntentID(name: i.name, items: items)
            i.order = (intents.map(\.order).filter { $0 < Int.max }.max() ?? -1) + 1
        }
        library.save(i)
        if let n = intents.firstIndex(where: { $0.id == i.id }) { intents[n] = i } else { intents.append(i) }
        if isNew { section = .intent(i.id) }
    }

    /// Drag in the sidebar, Move Up and Move Down.
    func moveIntents(from: IndexSet, to: Int) {
        var list = intents
        list.move(fromOffsets: from, toOffset: to)
        for n in list.indices where list[n].order != n { list[n].order = n; library.save(list[n]) }
        intents = list
    }

    /// Deletes an Intent; its open Items wait in Triage. One Undo brings the file and every Item back as they were.
    func delete(_ intent: Intent) {
        guard intents.count > 1, let removed = library.delete(intent: intent) else { return }
        let shown = section == .intent(intent.id)
        intents.removeAll { $0.id == intent.id }
        if shown { section = .today }
        reload()
        offerUndo("Deleted “\(intent.name)”") {
            self.library.restore(removed)
            self.reload()
            if shown { self.section = .intent(intent.id) }
        }
    }
}

extension AppModel {
    /// Start (CONTRACT §6): marks the Item started, opens it, and sends its Intent's Start text (not shown as a bubble).
    /// Continue, for one already started, only opens it.
    /// A started Item with no conversation yet (started from Claude Code, or cleared) gets the Start text too.
    func startItem(_ item: Item) {
        reveal(item.id)
        if item.started == nil { start(item) }
        let chat = ChatHub.shared.conversation(for: .item(item.id))
        if chat.isEmpty, let text = intent(item.intent)?.start, !text.isEmpty { chat.send(text, start: true) }
    }

    /// Done, the same everywhere (Today, the Item page): done at once, here, without Claude; then "What came of it?"
    /// takes the caret in place.
    func finishAsking(_ item: Item) {
        askingOutcome = item.id
        finish(item)
    }

    /// "Drop it": the user's own click, with Undo.
    func dropWithUndo(_ item: Item) {
        let was = library.load(item.id) ?? item
        drop(item)
        offerUndo("Dropped “\(item.title)”", chain: false) {
            self.library.put(back: was)
            self.reload()
        }
    }
}
