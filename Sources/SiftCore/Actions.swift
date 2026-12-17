import Foundation

/// What the user does to an Item, shared by the app (Triage, detail pane) and `sift-mcp` (Claude Code).
/// Each change is applied to the freshest copy on disk, so a fetch or sort that just landed is not overwritten,
/// and an Item deleted meanwhile stays deleted.
public extension Library {
    /// Confirms or changes the Intent. Also "keep" for a keep-or-drop Item, and reopens a Done or dropped one.
    @discardableResult
    func accept(_ item: Item, as intent: Intent? = nil) -> Item {
        guard var it = load(item.id) else { return item }
        if it.status == .new {
            // Not sorted yet: keep it new so the Sorter still writes why, summary and tags, and mark the Intent as
            // the user's (confidence 1), which the Sorter keeps.
            it.intent = intent ?? it.intent ?? .reference
            it.confidence = 1
            save(it, message: "Intent \(it.id) → \(it.intent!.rawValue)")
            return it
        }
        // Expiry and keep-or-drop count from this decision, not from the first sort.
        it.sorted = Date()
        it.intent = intent ?? it.intent ?? it.alt ?? .reference
        it.status = .sorted
        it.unsure = nil
        it.confidence = 1
        it.touched = Date()
        it.doneAt = nil
        save(it, message: "Triage \(it.id) → \(it.intent!.rawValue)")
        return it
    }

    /// Drops an Item. The file stays with status dropped; git keeps history.
    @discardableResult
    func drop(_ item: Item) -> Item {
        guard var it = load(item.id) else { return item }
        it.status = .dropped
        it.doneAt = Date()
        save(it, message: "Drop \(it.id)")
        return it
    }

    @discardableResult
    func markDone(_ item: Item) -> Item {
        guard var it = load(item.id) else { return item }
        it.status = .done
        it.doneAt = Date()
        save(it, message: "Done \(it.id)")
        return it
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

    /// Deletes an Item's file. `restoreItem` puts it back.
    func delete(_ item: Item) -> Removed? { remove(url(for: item.id)) }

    func restoreItem(_ r: Removed) {
        restore(r)
        // The web fetch or the sort may have run while the Item was gone.
        guard let item = load(r.id), item.status == .new else { return }
        if item.url != nil, item.author == nil, item.kind == .link { Capture.fill(item, in: self) }
        else if self === Library.shared { Sorter.shared.schedule() }
    }

    /// Items waiting in Triage, oldest first.
    func triage(in items: [Item]? = nil) -> [Item] {
        (items ?? loadAll()).filter { $0.status == .triage }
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
                (item.next, 2), (item.url ?? "", 2), (item.author ?? "", 2),
                (item.project?.id ?? "", 3), (item.body, 1),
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
