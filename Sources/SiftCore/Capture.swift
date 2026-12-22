import Foundation

/// Turns what the user shares or types into Item files.
public enum Capture {
    /// Saves own text (Problem or Idea). Returns the saved Item.
    /// `written` is Claude's title and why from ⌘↩ in the capture panel, as the user accepted them.
    @discardableResult
    public static func own(_ text: String, kind: Kind, written: Writer.Draft? = nil, project: Project? = nil, in lib: Library = .shared) -> Item {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = written.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } ?? words
        var item = Item(id: lib.newID(title: title), title: Fetcher.firstLine(title, max: 120), kind: kind, source: .you)
        item.why = written?.why.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // The user's own words are kept whole in the body whenever the title is not all of them.
        if item.title != words { item.body = words }
        item.project = project
        // A Problem or Idea has its own list from the start (ADR 0006); the Sorter keeps it unless that Intent is gone.
        let home = kind == .problem ? "problems" : "ideas"
        if lib.loadIntents().contains(where: { $0.id == home }) { item.intent = home; item.confidence = 1 }
        lib.save(item, message: "Capture \(kind.rawValue): \(item.title)")
        if lib === Library.shared { Sorter.shared.schedule() }
        return item
    }

    /// Writes down something the user ruled out in life (ADR 0008): a no at once, in their words. Claude reads title, tries,
    /// dates and reason from the line in the background and fills only what is still open; what Claude Code already
    /// knows is given here.
    @discardableResult
    public static func no(_ text: String, title: String? = nil, tries: [Try] = [], reason: String? = nil, in lib: Library = .shared) -> Item {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = Fetcher.firstLine(title.map(ItemEdit.trim).flatMap { $0.isEmpty ? nil : $0 } ?? words, max: 120)
        var item = Item(id: lib.newID(title: name), title: name, kind: .thing, source: .you)
        item.status = .ruledOut
        item.body = words
        item.outcome = reason.map { Fetcher.firstLine(ItemEdit.trim($0), max: 300) }.flatMap { $0.isEmpty ? nil : $0 }
        item.tries = tries.isEmpty ? [unreadTry] : tries.map(\.raw)
        item.doneAt = item.created
        lib.save(item, message: "Ruled out: \(item.title)")
        if lib === Library.shared { Sorter.shared.readNoes() }
        return item
    }

    /// The one try of a no nobody has read yet: when is not known.
    static let unreadTry = Try(date: nil, result: .no).raw

    /// Saves a link at once (so nothing is lost), then fills it in from the web.
    /// `note` is any text shared along with the link.
    public static func link(_ raw: String, note: String? = nil, project: Project? = nil, in lib: Library = .shared,
                            onUpdate: (@Sendable (Item) -> Void)? = nil) -> Item {
        let urlString = Fetcher.normalize(raw)
        if var existing = lib.find(url: urlString) {
            switch existing.state {
            // Something kept, or news that expired, matters again: sort it afresh.
            case .expired, .gone:
                existing.status = .new
                existing.doneAt = nil
                existing.outcome = nil
                lib.save(existing, message: "Shared again: \(existing.id)")
                if lib === Library.shared { Sorter.shared.schedule() }
            // A no saved again has news: it is ready, and the page is read once more for what is true today.
            case .no:
                existing = lib.change(existing.id, now: "", by: urlString) ?? existing
                if lib === Library.shared { Sorter.shared.readNoes() }
            case .new, .triage, .untried, .works, .never: break
            }
            if let project { existing = lib.setProject(existing, to: project) }
            return existing
        }
        let u = URL(string: urlString)
        let host = u?.host()?.replacingOccurrences(of: "www.", with: "") ?? urlString
        // Readable, stable file names: x-karpathy-1234, github-sindresorhus-keyboardshortcuts, simonwillison-net-2026-dec-1.
        let path = (u?.pathComponents ?? []).filter { $0 != "/" && $0 != "status" && $0 != "index.html" }
        let stem = ([host.replacingOccurrences(of: ".com", with: "")] + path.suffix(3)).joined(separator: " ")
        var item = Item(id: lib.newID(title: stem), title: host, kind: .link, source: sourceFor(host))
        item.url = urlString
        if let note, !note.isEmpty, note != raw { item.body = "> \(note)\n" }
        item.project = project
        lib.save(item, message: "Capture link: \(urlString)")
        fill(item, in: lib, onUpdate: onUpdate)
        return item
    }

    /// Reads a saved link from the web and completes its Item. Always calls `onUpdate`, also when the Item was
    /// deleted meanwhile (it then stays deleted).
    static func fill(_ saved: Item, in lib: Library, onUpdate: (@Sendable (Item) -> Void)? = nil) {
        guard let url = saved.url else { return }
        Task.detached {
            let f = await Fetcher.fetch(url)
            guard var filled = lib.load(saved.id) else { onUpdate?(saved); return }
            if filled.status == .new {
                filled.title = f.title.isEmpty ? saved.title : f.title
                filled.kind = f.kind
            }
            filled.source = f.source
            filled.author = f.author
            let note = filled.body
            filled.body = (note.isEmpty ? "" : note + "\n") + f.text
            lib.save(filled, message: "Fetch \(saved.id)")
            onUpdate?(filled)
            if lib === Library.shared { Sorter.shared.schedule() }
        }
    }

    /// Shared text: a link inside it becomes a link Item; plain text becomes an Idea.
    @discardableResult
    public static func shared(text: String, project: Project? = nil, in lib: Library = .shared,
                              onUpdate: (@Sendable (Item) -> Void)? = nil) -> Item {
        if let url = Fetcher.firstURL(in: text) {
            return link(url, note: text, project: project, in: lib, onUpdate: onUpdate)
        }
        return own(text, kind: .idea, project: project, in: lib)
    }

    static func sourceFor(_ host: String) -> Source {
        if host.hasSuffix("x.com") || host.hasSuffix("twitter.com") { return .x }
        if host == "github.com" { return .github }
        return .web
    }
}
