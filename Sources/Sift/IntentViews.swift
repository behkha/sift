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
        if isNew { go(.untried); chip = i.id }
    }

    /// Move Left and Move Right on a chip.
    func moveIntents(from: IndexSet, to: Int) {
        var list = intents
        list.move(fromOffsets: from, toOffset: to)
        for n in list.indices where list[n].order != n { list[n].order = n; library.save(list[n]) }
        intents = list
    }

    /// Deletes an Intent; its open Items wait in Triage. One Undo brings the file and every Item back as they were.
    func delete(_ intent: Intent) {
        guard intents.count > 1, let removed = library.delete(intent: intent) else { return }
        let shown = chip == intent.id
        intents.removeAll { $0.id == intent.id }
        if shown { chip = nil }
        reload()
        offerUndo("Deleted “\(intent.name.isolated)”") {
            self.library.restore(removed)
            self.reload()
            if shown { self.chip = intent.id }
        }
    }
}
