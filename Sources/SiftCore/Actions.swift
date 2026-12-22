import Foundation

/// What the user does to an Item, shared by the app (Triage, detail pane) and `sift-mcp` (Claude Code).
/// Each change is applied to the freshest copy on disk, so a fetch or sort that just landed is not overwritten,
/// and an Item deleted meanwhile stays deleted.
public extension Library {
    /// Confirms or changes the Intent. Also "keep" for a keep-or-drop Item, and makes one that works, or a no, untried
    /// again (its tries stay). A thing from life has no Intent: its way back is a retest.
    @discardableResult
    func accept(_ item: Item, as intent: String? = nil) -> Item {
        guard var it = load(item.id), it.kind != .thing else { return item }
        if it.status == .new {
            // Not sorted yet: keep it new so the Sorter still writes why, summary and tags, and mark the Intent as
            // the user's (confidence 1), which the Sorter keeps.
            it.intent = intent ?? it.intent ?? "reference"
            it.confidence = 1
            save(it, message: "Intent \(it.id) → \(it.intent!)")
            return it
        }
        // Reopened after a verdict without Start (`record` set it), or from a no: not started after all.
        if it.status == .ruledOut || (it.status == .works && it.started == it.doneAt) { it.started = nil }
        // Untried again: the words of its last verdict stand in its tries. Kept words would make news that expires look like it worked.
        if !it.isOpen, !it.tries.isEmpty || it.state == .gone { it.outcome = nil }
        // Expiry and keep-or-drop count from this decision, not from the first sort.
        it.sorted = Date()
        it.intent = intent ?? it.intent ?? it.alt ?? "reference"
        it.status = .untried
        it.unsure = nil
        it.confidence = 1
        it.touched = Date()
        it.doneAt = nil
        it.never = false
        it.now = ""
        it.changed = []
        save(it, message: "Triage \(it.id) → \(it.intent!)")
        return it
    }

    /// The first Start, or Try again on a no: under way until its verdict (`record`).
    @discardableResult
    func start(_ item: Item) -> Item {
        guard var it = load(item.id) else { return item }
        guard it.status == .ruledOut ? !it.isRetesting : it.started == nil else { return it }
        it.started = Date()
        it.touched = Date()
        save(it, message: "Start \(it.id)")
        return it
    }

    /// Writes back an Item file exactly as it was (Undo of a change made by Claude in chat or by deleting an Intent).
    func put(back item: Item) {
        save(item, message: "Undo \(item.id)")
    }

    @discardableResult
    func touch(_ item: Item) -> Item {
        guard var it = load(item.id) else { return item }
        it.touched = Date()
        save(it, message: "Open \(it.id)")
        return it
    }

    /// Sets or clears the folder or repo an Item is about.
    @discardableResult
    func setProject(_ item: Item, to project: Project?) -> Item {
        guard var it = load(item.id) else { return item }
        it.project = project
        it.touched = Date()
        save(it, message: "Project \(it.id) → \(project?.id ?? "none")")
        return it
    }

    /// Applies the user's own changes to an Item's words. Only the fields set in `edit` change, so a sort, fetch
    /// or Claude Code change to another field meanwhile is kept.
    @discardableResult
    func edit(_ item: Item, _ edit: ItemEdit, keepsTry: Bool = false) -> Item {
        guard !edit.isEmpty, var it = load(item.id) else { return item }
        var refill = false
        if let t = edit.title.map(ItemEdit.trim), !t.isEmpty, t != it.title {
            // A Problem or Idea saved as one line keeps its words only in the title: move them to the body first.
            if it.kind.isOwn, it.body.isEmpty { it.body = it.title }
            it.title = Fetcher.firstLine(t, max: 200)
        }
        if let w = edit.why { it.why = ItemEdit.trim(w) }
        if let n = edit.next {
            // A new next step makes the short one stale: clear it (and its minutes) so the background fill writes both
            // again, unless this edit gives the short step too.
            if ItemEdit.trim(n) != it.next, edit.step == nil { it.step = ""; it.minutes = nil; refill = true }
            it.next = ItemEdit.trim(n)
        }
        if let d = edit.step { it.step = Fetcher.firstLine(ItemEdit.trim(d), max: 80) }
        if let m = edit.minutes { it.minutes = m > 0 ? Sorter.minuteSteps.min { abs($0 - m) < abs($1 - m) } : nil }
        if let o = edit.outcome {
            let was = it.outcome ?? ""
            it.outcome = ItemEdit.trim(o).isEmpty ? nil : Fetcher.firstLine(ItemEdit.trim(o), max: 300)
            // The words of the latest verdict stand in its try too, unless that try says something of its own.
            let said = it.outcome ?? ""
            if !it.isOpen, !keepsTry { it.changeLastTry { if $0.words.isEmpty || $0.words == was { $0.words = said } } }
        }
        if let w = edit.when, it.status == .ruledOut {
            let d = LooseDate(typed: w)
            if d != nil || ["", "?"].contains(ItemEdit.trim(w)) { it.changeLastTry { $0.date = d } }
        }
        if let c = edit.command { it.command = ItemEdit.trim(c).isEmpty ? nil : ItemEdit.trim(c) }
        if let tags = edit.tags { it.tags = ItemEdit.clean(tags) }
        // The body of a Problem or Idea is the user's own words; on a link it is fetched text, never edited here.
        if let note = edit.note, it.kind.isOwn { it.body = ItemEdit.trim(note) }
        it.touched = Date()
        save(it, message: "Edit \(it.id)")
        if refill, self === Library.shared { Sorter.shared.fillSteps() }
        return it
    }

    /// Deletes an Item's file. `restoreItem` puts it back.
    func delete(_ item: Item) -> Removed? { remove(url(for: item.id)) }

    // MARK: Intents

    /// What deleting an Intent changed, so one Undo puts it all back.
    struct IntentRemoval: Sendable {
        public let file: Removed
        /// Every Item as it was before it moved to Triage.
        public let items: [Item]
    }

    /// Deletes an Intent's file and sends its open Items to Triage. Refused for the last Intent.
    func delete(intent: Intent) -> IntentRemoval? {
        let all = loadIntents()
        guard all.count > 1, all.contains(where: { $0.id == intent.id }) else { return nil }
        let before = loadAll().filter { $0.intent == intent.id && $0.isOpen }
        guard let file = remove(url(intent: intent.id)) else { return nil }
        for var it in before {
            it.status = .triage
            it.unsure = "Its Intent “\(intent.name)” was deleted."
            save(it, message: "Triage \(it.id): \(intent.id) deleted")
        }
        return IntentRemoval(file: file, items: before)
    }

    /// Undoes `delete(intent:)`: the file, and every Item as it was.
    func restore(_ r: IntentRemoval) {
        restore(r.file)
        for it in r.items where load(it.id) != nil { put(back: it) }
    }

    func restoreItem(_ r: Removed) {
        restore(r)
        // The web fetch or the sort may have run while the Item was gone.
        guard let item = load(r.id), item.status == .new else { return }
        if item.url != nil, item.author == nil, item.kind == .link { Capture.fill(item, in: self) }
        else if self === Library.shared { Sorter.shared.schedule() }
    }

    /// Items waiting in Triage, oldest first: unsure, keep-or-drop, and any whose Intent has no file.
    func triage(in items: [Item]? = nil, intents: [Intent]? = nil) -> [Item] {
        let known = Set((intents ?? loadIntents()).map(\.id))
        return (items ?? loadAll()).filter { $0.needsTriage(known) }
            .sorted { ($0.sorted ?? $0.created) < ($1.sorted ?? $1.created) }
    }

    /// Items matching every word of `query` (title, why, summary, next, tags, URL, author, body),
    /// best match first, then newest. An empty query matches everything, newest first.
    func search(_ query: String, in items: [Item]? = nil) -> [Item] {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let all = items ?? loadAll()
        guard !words.isEmpty else { return all.sorted { $0.created > $1.created } }
        let scored: [(Int, Item)] = all.compactMap { item in
            let fields: [(String, Int)] = [
                (item.title, 5), (item.tags.joined(separator: " "), 4), (item.why, 3), (item.summary, 2),
                (item.next, 2), (item.step, 3), (item.outcome ?? "", 2), (item.url ?? "", 2), (item.author ?? "", 2),
                (item.now, 2), (item.log.map(\.words).joined(separator: " "), 2), (item.project?.id ?? "", 3), (item.body, 1),
            ]
            var total = 0
            for w in words {
                let hit = fields.reduce(0) { $0 + ($1.0.lowercased().contains(w) ? $1.1 : 0) }
                if hit == 0 { return nil }
                total += hit
            }
            return (total, item)
        }
        return scored.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.created > $1.1.created }.map(\.1)
    }
}

/// The user's own changes to an Item's words (Edit in the detail pane, `edit_item` in Claude Code).
/// A field left nil stays as it is.
public struct ItemEdit: Sendable, Equatable {
    public var title: String?
    /// Why it matters to the user.
    public var why: String?
    public var next: String?
    /// The next step as a short title (`do`).
    public var step: String?
    /// 0 removes it.
    public var minutes: Int?
    /// What came of it, or a no's reason; empty removes it.
    public var outcome: String?
    /// When the latest no was given: yyyy, yyyy-MM or yyyy-MM-dd, not ahead of today; empty or ? means nobody knows.
    public var when: String?
    /// Empty removes the command.
    public var command: String?
    public var tags: [String]?
    /// The user's own words on a Problem or Idea (the Item's body).
    public var note: String?

    public init(title: String? = nil, why: String? = nil, next: String? = nil, step: String? = nil, minutes: Int? = nil,
                outcome: String? = nil, when: String? = nil, command: String? = nil, tags: [String]? = nil, note: String? = nil) {
        self.title = title
        self.why = why
        self.next = next
        self.step = step
        self.minutes = minutes
        self.outcome = outcome
        self.when = when
        self.command = command
        self.tags = tags
        self.note = note
    }

    public var isEmpty: Bool { self == ItemEdit() }

    static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Trimmed, without empty ones or repeats, in the order given.
    public static func clean(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.map(trim).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}

// MARK: Undo of one change

public extension Library {
    /// Takes back one change and nothing else: every field that differs between `before` and `after` goes back to its
    /// `before` value, but only where the file still holds what the change wrote. A field the user (or anyone) changed
    /// since stays as it is now. Returns the Item as written, or nil when it is gone.
    @discardableResult
    func revert(_ id: String, from after: Item, to before: Item) -> Item? {
        guard let now = load(id) else { return nil }
        let b = Self.fields(before), a = Self.fields(after)
        var n = Self.fields(now)
        var changed = false
        for key in Set(b.keys).union(a.keys) where b[key] != a[key] && n[key] == a[key] {
            n[key] = b[key]
            changed = true
        }
        guard changed else { return now }
        var text = "---\n"
        for (k, v) in n.sorted(by: { $0.key < $1.key }) where k != "\u{0}body" { text += "\(k): \(v)\n" }
        text += "---\n\n\(n["\u{0}body"] ?? "")\n"
        guard let item = Frontmatter.decode(id: id, text: text) else { return nil }
        save(item, message: "Undo \(id)")
        return item
    }

    /// An Item as its frontmatter lines, plus its body under a key no line can have.
    private static func fields(_ i: Item) -> [String: String] {
        guard let (map, body) = Frontmatter.split(Frontmatter.encode(i)) else { return [:] }
        var m = map
        m["\u{0}body"] = body
        return m
    }
}

extension Intent {
    /// The same for an Intent: each field `after` changed from `before` goes back, where it still holds `after`'s value.
    public func reverting(from after: Intent, to before: Intent) -> Intent {
        var i = self
        if after.name != before.name, i.name == after.name { i.name = before.name }
        if after.icon != before.icon, i.icon == after.icon { i.icon = before.icon }
        if after.color != before.color, i.color == after.color { i.color = before.color }
        if after.left != before.left, i.left == after.left { i.left = before.left }
        if after.about != before.about, i.about == after.about { i.about = before.about }
        if after.start != before.start, i.start == after.start { i.start = before.start }
        return i
    }
}
