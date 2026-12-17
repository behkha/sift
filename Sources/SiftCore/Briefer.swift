import Foundation

/// A Story: one news event several know Items talk about (`~/Sift/stories/<id>.md`).
public struct Story: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var created: Date
}

extension Library {
    public func loadStories() -> [Story] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: stories.path)) ?? []
        return names.filter { $0.hasSuffix(".md") }.compactMap { name in
            let id = String(name.dropLast(3))
            guard let t = try? String(contentsOf: stories.appending(path: name), encoding: .utf8),
                  let item = Frontmatter.decode(id: id, text: t) else { return nil }
            return Story(id: id, title: item.title, created: item.created)
        }
    }

    /// Creates a Story file if it is new; returns its id.
    public func story(titled title: String, existing: [Story]) -> String {
        if let s = existing.first(where: { $0.id == title || $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
            return s.id
        }
        let id = "\(Self.dayFormatter.string(from: Date()))-\(Self.slug(title))"
        let url = stories.appending(path: "\(id).md")
        if !FileManager.default.fileExists(atPath: url.path) {
            let text = "---\ntitle: \(Frontmatter.quote(title))\ncreated: \(Frontmatter.iso.string(from: Date()))\n---\n\n"
                + "Items: see `story: \(id)` in items/.\n"
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
        return id
    }
}

/// Writes Briefs with `claude -p` (model and effort from the "brief" job in settings.json).
public final class Briefer: @unchecked Sendable {
    public static let shared = Briefer(library: .shared)
    let lib: Library
    private let queue = DispatchQueue(label: "sift.briefer")
    private var busy: Set<String> = []
    private let lock = NSLock()
    public var onChange: (@Sendable () -> Void)?
    /// Every finished write, scheduled ones too: the kind, and what went wrong if it did.
    public var onFinish: (@Sendable (String, Claude.Failure?) -> Void)?

    public init(library: Library) { lib = library }

    public func isWriting(_ kind: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return busy.contains(kind)
    }

    /// Writes one Brief in the background. `kind` is a Recipe id, or `Brief.project` with its build Item.
    public func write(_ kind: String, item: Item? = nil, done: (@Sendable (Result<Brief, Claude.Failure>) -> Void)? = nil) {
        lock.lock()
        let inserted = busy.insert(kind).inserted
        lock.unlock()
        guard inserted else { return }
        onChange?()
        queue.async { [self] in
            let result = run(kind, item: item)
            lock.lock(); busy.remove(kind); lock.unlock()
            if case .success(let b) = result { lib.save(b) }
            let cb = onChange, finish = onFinish
            var failure: Claude.Failure?
            if case .failure(let f) = result { failure = f }
            let failed = failure
            DispatchQueue.main.async {
                cb?()
                finish?(kind, failed)
                done?(result)
            }
        }
    }

    /// Writes each Recipe's Brief on its day, once, when it has something to write from.
    public func writeDue(now: Date = Date()) {
        let due = lib.loadRecipes().filter { $0.every.includes(now) }
        guard !due.isEmpty else { return }
        let briefs = lib.loadBriefs(), items = lib.loadAll()
        for r in due where !briefs.contains(where: { $0.kind == r.id && Calendar.current.isDate($0.created, inSameDayAs: now) })
            && !r.pool(items, now: now).isEmpty {
            write(r.id)
        }
    }

    private func run(_ kind: String, item: Item?) -> Result<Brief, Claude.Failure> {
        let settings = lib.loadSettings()
        let all = lib.loadAll()
        let prompt: String, title: String
        if kind == Brief.project {
            guard let item else { return .failure(.failed("No build Item given")) }
            prompt = BriefPrompt.project(item, all: all, news: Set(SortPrompt.news(lib.loadIntents())), settings: settings)
            title = "Project brief: \(item.title)"
        } else {
            guard let recipe = lib.loadRecipes().first(where: { $0.id == kind }) else { return .failure(.failed("This Brief was deleted")) }
            let pool = recipe.pool(all)
            guard !pool.isEmpty else {
                let span = recipe.days == nil ? "" : " in the \(Recipe.daysPhrase(recipe.days))"
                return .failure(.failed("Nothing saved in \(recipe.fromPhrase(lib.loadIntents()))\(span)."))
            }
            prompt = BriefPrompt.recipe(recipe, pool: pool, settings: settings)
            title = recipe.name
        }
        switch Claude.run(prompt: prompt, schema: BriefPrompt.schema, job: settings.job("brief"),
                          settings: settings, cwd: lib.root) {
        case .failure(let f): return .failure(f)
        case .success(let obj):
            let secs = ((obj["sections"] as? [[String: Any]]) ?? []).map {
                BriefSection(title: Writer.clean($0["title"] as? String ?? "", name: settings.name), body: Writer.clean($0["body"] as? String ?? "", name: settings.name),
                             meta: $0["meta"] as? String ?? "",
                             items: (($0["items"] as? [String]) ?? []).filter { id in all.contains { $0.id == id } })
            }.filter { !$0.title.isEmpty }
            let day = Library.dayFormatter.string(from: Date())
            let suffix = item.map { "-\(Library.slug($0.title, max: 30))" } ?? ""
            return .success(Brief(id: "\(kind)-\(day)\(suffix)", kind: kind, title: title,
                                  lede: Writer.clean(obj["lede"] as? String ?? "", name: settings.name), sections: secs, item: item?.id))
        }
    }
}

enum BriefPrompt {
    static func about(_ settings: SiftSettings) -> String {
        """
        You write Briefs for \(settings.who)'s personal inbox, Sift. It holds links, tools, repos and posts they saved, \
        and their own Problems (small everyday annoyances) and Ideas.
        \(settings.aboutPrompt)
        Write plainly: short sentences, concrete facts, no hype, no emoji, no greeting. Each section has a title, a \
        body (1-4 sentences, markdown allowed), a short meta line, and the ids of the Items it uses.

        """
    }

    static func list(_ items: [Item], full: Bool = false) -> String {
        items.map { i in
            var s = "- id: \(i.id) | \(i.kind.rawValue) | \(i.intent ?? "-") | \(i.title)"
            if let u = i.url { s += " | \(u)" }
            if let st = i.story { s += " | story: \(st)" }
            if let p = i.project { s += " | project: \(p.id)" }
            let text = i.summary.isEmpty ? String(i.body.prefix(full ? 600 : 240)) : i.summary
            if !text.isEmpty { s += "\n  \(text.replacingOccurrences(of: "\n", with: " "))" }
            return s
        }.joined(separator: "\n")
    }

    static func recipe(_ r: Recipe, pool: [Item], settings: SiftSettings) -> String {
        let asked = r.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        return about(settings) + """
        Write the Brief "\(r.name)", at most 7 sections. Items that share a `story` are about the same event. Put every \
        Item a section uses in its `items`, so its sources can be opened. Leave meta empty unless the request asks for a line under each section. \
        lede: one short line on what is in this Brief, e.g. "14 posts, 3 stories".

        What \(settings.who) asked for:
        \(asked.isEmpty ? "The most useful things in these Items." : asked)

        Items:
        \(list(Array(pool.prefix(120))))
        """
    }

    static func project(_ item: Item, all: [Item], news: Set<String>, settings: SiftSettings) -> String {
        // Everything open except news, which expires: tools, references and the user's own Problems and Ideas.
        let pool = all.filter { $0.isOpen && $0.id != item.id && !news.contains($0.intent ?? "") }
        return about(settings) + """
        Write a project brief for this Item. Sections, in order: "Goal" (one paragraph), \
        "Scope Guard" (the smallest version worth shipping and what to cut), "First steps" (3-5 steps as a \
        markdown list), "Saved things that help" (Items from the pool that apply, with why), "Risks". \
        lede: one sentence.

        Item:
        \(list([item], full: true))

        Pool:
        \(list(Array(pool.prefix(80))))
        """
    }

    static let schema = """
    {"type":"object","properties":{"lede":{"type":"string"},"sections":{"type":"array","items":{"type":"object",\
    "properties":{"title":{"type":"string"},"body":{"type":"string"},"meta":{"type":"string"},\
    "items":{"type":"array","items":{"type":"string"}}},"required":["title","body","meta","items"]}}},\
    "required":["lede","sections"]}
    """
}
