import Foundation

/// One section of a Brief: a news Story, a weekend project, a thing to try.
public struct BriefSection: Hashable, Sendable {
    public var title: String
    public var body: String
    /// Small grey line under the body ("6 posts · support.claude.com").
    public var meta: String
    /// Item ids this section came from.
    public var items: [String]

    public init(title: String, body: String, meta: String = "", items: [String] = []) {
        self.title = title
        self.body = body
        self.meta = meta
        self.items = items
    }
}

/// A Brief file: frontmatter + `## ` sections. Plain markdown so Claude Code reads it too.
public struct Brief: Identifiable, Hashable, Sendable {
    public var id: String
    /// The id of the Recipe it was written from, or `Brief.project`.
    public var kind: String
    public var title: String
    /// One line under the title ("14 posts, 3 stories").
    public var lede: String
    public var created: Date
    public var sections: [BriefSection]
    /// The Item a project brief was written from.
    public var item: String?

    /// The kind of a project brief: written from one build Item, so it has no Recipe.
    public static let project = "project"

    public init(id: String, kind: String, title: String, lede: String, created: Date = Date(), sections: [BriefSection], item: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.lede = lede
        self.created = created
        self.sections = sections
        self.item = item
    }

    public func markdown() -> String {
        var s = "---\nkind: \(kind)\ntitle: \(Frontmatter.quote(title))\nlede: \(Frontmatter.quote(lede))\n"
        if let item { s += "item: \(Frontmatter.quote(item))\n" }
        s += "created: \(Frontmatter.iso.string(from: created))\n---\n\n# \(title)\n\n\(lede)\n"
        for sec in sections {
            s += "\n## \(sec.title)\n\n\(sec.body)\n"
            if !sec.meta.isEmpty { s += "\n_\(sec.meta)_\n" }
            if !sec.items.isEmpty { s += "\nItems: \(sec.items.map { "[[\($0)]]" }.joined(separator: " "))\n" }
        }
        return s
    }

    public static func parse(id: String, text: String) -> Brief? {
        guard text.hasPrefix("---") else { return nil }
        let lines = text.components(separatedBy: "\n")
        guard let end = lines.dropFirst().firstIndex(of: "---") else { return nil }
        var map: [String: String] = [:]
        for l in lines[1..<end] {
            guard let c = l.firstIndex(of: ":") else { continue }
            map[String(l[..<c]).trimmingCharacters(in: .whitespaces)] =
                Frontmatter.unquote(String(l[l.index(after: c)...]).trimmingCharacters(in: .whitespaces))
        }
        guard let kind = map["kind"], !kind.isEmpty else { return nil }
        var sections: [BriefSection] = []
        var current: BriefSection?
        var bodyLines: [String] = []
        func flush() {
            guard var c = current else { return }
            var body: [String] = []
            for l in bodyLines {
                let t = l.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("_"), t.hasSuffix("_"), t.count > 2 { c.meta = String(t.dropFirst().dropLast()) }
                else if t.hasPrefix("Items: ") {
                    c.items = t.dropFirst(7).split(separator: " ").map {
                        $0.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                    }
                } else { body.append(l) }
            }
            c.body = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            sections.append(c)
        }
        for l in lines[(end + 1)...] {
            if l.hasPrefix("## ") {
                flush()
                current = BriefSection(title: String(l.dropFirst(3)), body: "")
                bodyLines = []
            } else if current != nil {
                bodyLines.append(l)
            }
        }
        flush()
        return Brief(id: id, kind: kind, title: map["title"] ?? kind, lede: map["lede"] ?? "",
                     created: map["created"].flatMap { Frontmatter.iso.date(from: $0) } ?? Date(), sections: sections, item: map["item"])
    }
}

extension Library {
    public func loadBriefs() -> [Brief] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: briefs.path)) ?? []
        return names.filter { $0.hasSuffix(".md") }.compactMap { name in
            let id = String(name.dropLast(3))
            guard let t = try? String(contentsOf: briefs.appending(path: name), encoding: .utf8) else { return nil }
            return Brief.parse(id: id, text: t)
        }.sorted { $0.created > $1.created }
    }

    public func save(_ brief: Brief) {
        try? brief.markdown().write(to: briefs.appending(path: "\(brief.id).md"), atomically: true, encoding: .utf8)
        commit("Brief \(brief.id)")
    }
}
