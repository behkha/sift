import Foundation

/// What the user means to do with an Item (ADR 0006): one file per Intent in `~/Sift/intents/<id>.md`, the user's to
/// add, change, order and delete. The text before `## Start` says what goes here (the Sorter sorts by it); the text
/// after it is what Claude does when the user presses Start. No Start text: a list of things you keep, not do.
public struct Intent: Identifiable, Hashable, Sendable {
    /// File name without extension; stable when the Intent is renamed. Items name it in `intent:`.
    public var id: String
    public var name: String
    /// An SF Symbol name, or one emoji.
    public var icon: String
    public var color: IntentColor
    public var left: Left
    /// Place in the sidebar and in Triage.
    public var order: Int
    /// What goes here, in the user's words.
    public var about: String
    /// What Claude does on Start. Empty: nothing to start.
    public var start: String

    public init(id: String, name: String, icon: String, color: IntentColor, left: Left = .stay, order: Int = 0,
                about: String, start: String = "") {
        self.id = id; self.name = name; self.icon = icon; self.color = color; self.left = left
        self.order = order; self.about = about; self.start = start
    }

    /// Something you start and finish: Start button, minutes, first tries, a verdict.
    public var canStart: Bool { !start.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// One emoji rather than an SF Symbol name.
    public var isEmoji: Bool { Self.isEmoji(icon) }

    public static func isEmoji(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first else { return false }
        return !first.isASCII && s.count == 1
    }

    /// What happens to an Item left alone in this Intent.
    public enum Left: Hashable, Sendable {
        case stay
        /// Back to Triage as "keep or drop?" after this many days untouched.
        case ask(Int)
        /// Done by Expiry after this many days.
        case expire(Int)

        public init(_ raw: String) {
            let parts = raw.lowercased().split(separator: " ")
            let days = parts.count > 1 ? Int(parts[1]).flatMap { $0 > 0 ? $0 : nil } : nil
            switch (parts.first, days) {
            case ("ask", let d?): self = .ask(d)
            case ("expire", let d?): self = .expire(d)
            default: self = .stay
            }
        }

        public var raw: String {
            switch self {
            case .stay: "stay"
            case .ask(let d): "ask \(d)"
            case .expire(let d): "expire \(d)"
            }
        }

        /// Reads after "If I leave it, ".
        public var phrase: String {
            switch self {
            case .stay: "do nothing"
            case .ask(let d): "ask me after \(d) days"
            case .expire(let d): "let it expire after \(d) days"
            }
        }

        /// The choices in the Intent maker.
        public static let choices: [Left] = [.stay, .ask(30), .ask(60), .ask(90), .expire(7), .expire(30)]
    }

    // MARK: File

    public func markdown() -> String {
        var s = "---\nname: \(Frontmatter.quote(name))\nicon: \(Frontmatter.quote(icon))\ncolor: \"\(color.rawValue)\"\n"
        s += "left: \(left.raw)\norder: \(order)\n---\n\n\(about.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        let st = start.trimmingCharacters(in: .whitespacesAndNewlines)
        if !st.isEmpty { s += "\n## Start\n\n\(st)\n" }
        return s
    }

    public static func parse(id: String, text: String) -> Intent? {
        guard let (map, body) = Frontmatter.split(text) else { return nil }
        func str(_ k: String) -> String? { map[k].map(Frontmatter.unquote).flatMap { $0.isEmpty ? nil : $0 } }
        var about = body, start = ""
        if let r = body.range(of: #"(?m)^##\s+Start\s*$"#, options: .regularExpression) {
            about = String(body[..<r.lowerBound])
            start = String(body[r.upperBound...])
        }
        return Intent(id: id, name: str("name") ?? id, icon: str("icon") ?? "circle",
                      color: str("color").flatMap { IntentColor(rawValue: $0.lowercased()) } ?? .gray,
                      left: Left(str("left") ?? "stay"), order: str("order").flatMap { Int($0) } ?? Int.max,
                      about: about.trimmingCharacters(in: .whitespacesAndNewlines),
                      start: start.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: Starters

    /// Copied once into a library that has no `intents/` folder; after that they are the user's.
    /// `knowDays` and `keepDays` carry the old settings `knowExpiryDays` and `keepOrDropDays` over.
    public static func starters(knowDays: Int = 30, keepDays: Int = 60) -> [Intent] {
        [
            Intent(id: "read", name: "Read", icon: "book", color: .blue, left: .ask(keepDays), order: 0,
                   about: "Worth reading in full later: long-form writing and deep explanations.",
                   start: "Give me the two-minute version: what it says, in plain words, and the one part worth my time. Then ask what I want to go deeper on."),
            Intent(id: "try", name: "Try", icon: "flask", color: .orange, order: 1,
                   about: "A tool, skill, prompt, repo or technique to try or install soon.",
                   start: "Walk me through trying it in 15 minutes: exact steps for my Mac, one at a time. Show any command before I run it, and wait for me after each step."),
            Intent(id: "build", name: "Build", icon: "hammer", color: .purple, left: .ask(keepDays), order: 2,
                   about: "Something to build: a project, or a Problem or Idea worth one.",
                   start: "Help me build the smallest version that works: say what it is in one line, what to cut, and the first step I can do now. One step at a time."),
            Intent(id: "ideas", name: "Ideas", icon: "lightbulb", color: .yellow, order: 3,
                   about: "My own Ideas: possible solutions or products, often for a Problem.",
                   start: "Ask me one question at a time until the idea is clear. Then propose the smallest version worth making, and offer to move it to Build."),
            Intent(id: "problems", name: "Problems", icon: "exclamationmark.circle", color: .red, order: 4,
                   about: "My own Problems: small everyday annoyances, noted before any solution exists.",
                   start: "Ask me one question at a time about when it happens and what it costs me. Then propose the smallest fix, and offer to move it to Build."),
            Intent(id: "know", name: "Know", icon: "newspaper", color: .gray, left: .expire(knowDays), order: 5,
                   about: "News worth knowing this week. Most news posts go here."),
            Intent(id: "reference", name: "Reference", icon: "bookmark", color: .teal, order: 6,
                   about: "Docs and resources to look up when needed."),
        ]
    }

    /// Ids the app already uses for its own pages (`sift://open?section=`).
    public static let reserved: Set<String> = ["month", "untried", "works", "out", "today", "triage", "done", "settings", "ref", "project", "chat",
                                               // YAML readers take these for booleans and null.
                                               "yes", "no", "true", "false", "on", "off", "null"]
}

/// The 12 colours an Intent can have. The app maps each to its light and dark value.
public enum IntentColor: String, CaseIterable, Codable, Sendable {
    case red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown, gray
}

extension Library {
    public var intentsDir: URL { root.appending(path: "intents", directoryHint: .isDirectory) }

    /// The user's Intents in their order. A library that was never migrated (no `intents/` folder, e.g. `sift-mcp`
    /// before the app first opened it) reads as the starters, so nothing ever has zero Intents.
    public func loadIntents() -> [Intent] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: intentsDir.path) else {
            let s = rawSettings()
            return Intent.starters(knowDays: s["knowExpiryDays"] as? Int ?? 30, keepDays: s["keepOrDropDays"] as? Int ?? 60)
        }
        let names = (try? fm.contentsOfDirectory(atPath: intentsDir.path)) ?? []
        let found = names.filter { $0.hasSuffix(".md") }.compactMap { name -> Intent? in
            guard let t = try? String(contentsOf: intentsDir.appending(path: name), encoding: .utf8) else { return nil }
            // Ids are lowercase everywhere (Items write them that way); a hand-made `Watch.md` still matches.
            return Intent.parse(id: Frontmatter.intentID(String(name.dropLast(3))), text: t)
        }.sorted { $0.order != $1.order ? $0.order < $1.order : $0.id < $1.id }
        return found
    }

    public func url(intent id: String) -> URL { intentsDir.appending(path: "\(id).md") }

    public func save(_ intent: Intent) {
        try? FileManager.default.createDirectory(at: intentsDir, withIntermediateDirectories: true)
        queueWrite(intent.markdown(), to: url(intent: intent.id))
        commit("Intent \(intent.id)")
    }

    /// A free id for a new Intent: not another Intent's, a Recipe's, an app page's, or one old Items still carry.
    public func newIntentID(name: String, items: [Item]? = nil) -> String {
        var taken = Set(loadIntents().map(\.id) + loadRecipes().map(\.id) + loadBriefs().map(\.kind)) .union(Intent.reserved)
        for i in items ?? loadAll() { if let v = i.intent { taken.insert(v) }; if let v = i.alt { taken.insert(v) } }
        let base = Self.slug(name, max: 30)
        var id = base, n = 2
        while taken.contains(id) { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    /// `settings.json` as plain JSON, for keys `SiftSettings` no longer has.
    func rawSettings() -> [String: Any] {
        guard let d = try? Data(contentsOf: settingsURL),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return obj
    }
}

public extension Array where Element == Intent {
    func named(_ id: String?) -> Intent? { id.flatMap { id in first { $0.id == id } } }
    /// The Intent's name, or the id itself for one that has no file.
    func title(_ id: String?) -> String { id.map { named($0)?.name ?? $0 } ?? "" }
}
