import Foundation

/// Reads and writes an Item as markdown with YAML frontmatter.
/// Strings are written as JSON-quoted scalars and lists as JSON arrays, which are valid YAML,
/// so any YAML reader (and Claude Code) can read the files, and this codec stays tiny.
public enum Frontmatter {
    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Claude Code may write `2026-12-15T10:00:00.000Z`.
    static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    public static func encode(_ item: Item) -> String {
        var lines = ["---"]
        func put(_ key: String, _ value: String?) {
            guard let value, !value.isEmpty else { return }
            lines.append("\(key): \(quote(value))")
        }
        func putRaw(_ key: String, _ value: String?) {
            guard let value, !value.isEmpty else { return }
            lines.append("\(key): \(value)")
        }
        func putList(_ key: String, _ list: [String]) {
            guard !list.isEmpty else { return }
            lines.append("\(key): [\(list.map(quote).joined(separator: ", "))]")
        }
        func putDate(_ key: String, _ d: Date?) {
            guard let d else { return }
            lines.append("\(key): \(iso.string(from: d))")
        }
        put("title", item.title)
        putRaw("kind", item.kind.rawValue)
        putRaw("intent", item.intent)
        putRaw("status", item.status.rawValue)
        putRaw("source", item.source.rawValue)
        put("url", item.url)
        put("author", item.author)
        putList("tags", item.tags)
        put("why", item.why)
        put("summary", item.summary)
        put("next", item.next)
        put("do", item.step)
        if let m = item.minutes { lines.append("minutes: \(m)") }
        put("command", item.command)
        put("scope_guard", item.scopeGuard)
        if let c = item.confidence { lines.append("confidence: \(String(format: "%.2f", c))") }
        putRaw("alt", item.alt)
        put("unsure", item.unsure)
        put("story", item.story)
        putList("related", item.related)
        put("project", item.project?.id)
        putDate("created", item.created)
        putDate("sorted", item.sorted)
        putDate("touched", item.touched)
        putDate("done", item.doneAt)
        putDate("started", item.started)
        put("outcome", item.outcome)
        putList("tries", item.tries)
        put("now", item.now)
        putList("changed", item.changed)
        if item.never { lines.append("never: true") }
        for (k, v) in item.extra.sorted(by: { $0.key < $1.key }) { lines.append("\(k): \(v)") }
        lines.append("---")
        lines.append("")
        lines.append(item.body)
        return lines.joined(separator: "\n") + (item.body.hasSuffix("\n") ? "" : "\n")
    }

    public static func decode(id: String, text: String) -> Item? {
        guard let (map, body) = split(text) else { return nil }

        func str(_ k: String) -> String? {
            guard let raw = map[k], !raw.isEmpty else { return nil }
            return unquote(raw)
        }
        func list(_ k: String) -> [String] { Self.list(map[k]) }
        func date(_ k: String) -> Date? { str(k).flatMap { iso.date(from: $0) ?? isoFractional.date(from: $0) } }

        var item = Item(
            id: id,
            title: str("title") ?? id,
            kind: str("kind").flatMap(Kind.init(rawValue:)) ?? .link,
            source: str("source").flatMap(Source.init(rawValue:)) ?? .web,
            created: date("created") ?? Date()
        )
        item.intent = str("intent").map(Self.intentID)
        item.status = str("status").flatMap(Status.init(rawValue:)) ?? .new
        item.url = str("url")
        item.author = str("author")
        item.tags = list("tags")
        item.why = str("why") ?? ""
        item.summary = str("summary") ?? ""
        item.next = str("next") ?? ""
        item.step = str("do") ?? ""
        item.minutes = str("minutes").flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
        item.command = str("command")
        item.scopeGuard = str("scope_guard")
        item.confidence = str("confidence").flatMap(Double.init)
        item.alt = str("alt").map(Self.intentID)
        item.unsure = str("unsure")
        item.story = str("story")
        item.related = list("related")
        item.project = str("project").flatMap(Project.init)
        item.sorted = date("sorted")
        item.touched = date("touched")
        item.doneAt = date("done")
        item.started = date("started")
        item.outcome = str("outcome")
        item.tries = list("tries")
        item.now = str("now") ?? ""
        item.changed = list("changed")
        item.never = str("never")?.lowercased() == "true"
        item.extra = map.filter { k, v in !known.contains(k) && !v.isEmpty && k.wholeMatch(of: #/[A-Za-z_][\w-]*/#) != nil }
        item.body = body
        return item
    }

    /// Every key this version reads. Any other line stays in the file as it is, so a later version's fields survive.
    static let known: Set<String> = [
        "title", "kind", "intent", "status", "source", "url", "author", "tags", "why", "summary", "next", "do", "minutes",
        "command", "scope_guard", "confidence", "alt", "unsure", "story", "related", "project", "created", "sorted",
        "touched", "done", "started", "outcome", "tries", "now", "changed", "never",
    ]

    /// An Intent id as written by hand or by an older Sift: lowercased, `ref` meaning reference.
    public static func intentID(_ raw: String) -> String {
        let s = raw.lowercased().trimmingCharacters(in: .whitespaces)
        return s == "ref" ? "reference" : s
    }

    /// The raw `key: value` lines between the `---` marks, and the text after them.
    static func split(_ text: String) -> (map: [String: String], body: String)? {
        guard text.hasPrefix("---") else { return nil }
        let parts = text.components(separatedBy: "\n")
        guard let end = parts.dropFirst().firstIndex(of: "---") else { return nil }
        var map: [String: String] = [:]
        for line in parts[1..<end] {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            map[key] = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }
        return (map, parts[(end + 1)...].joined(separator: "\n").trimmingCharacters(in: .newlines))
    }

    static func list(_ raw: String?) -> [String] {
        guard let raw, let data = raw.data(using: .utf8) else { return [] }
        if let arr = try? JSONSerialization.jsonObject(with: data) as? [String] { return arr }
        // Plain YAML flow list: [a, b]
        return raw.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            .split(separator: ",").map { unquote($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
    }

    static func quote(_ s: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: [s], options: [.withoutEscapingSlashes])
        guard let data, let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        return String(json.dropFirst().dropLast())
    }

    static func unquote(_ s: String) -> String {
        if s.hasPrefix("\""), let data = "[\(s)]".data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String], let v = arr.first {
            return v
        }
        if s.hasPrefix("'"), s.hasSuffix("'"), s.count >= 2 {
            return String(s.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return s
    }
}
