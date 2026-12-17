import Foundation

/// ⌘↩ in the capture panel: Claude turns a rough note into a clear Problem or Idea before it is saved.
/// The panel keeps working without it: ↩ always saves the user's own words.
public enum Writer {
    public struct Draft: Sendable, Equatable {
        public var title: String
        public var why: String
        public var kind: Kind
        public init(title: String, why: String, kind: Kind) {
            self.title = title; self.why = why; self.kind = kind
        }
    }

    /// Past this, the panel stops waiting and keeps the user's words.
    public static let timeout: TimeInterval = 20

    /// Blocks for up to `timeout`: call it off the main actor.
    public static func write(_ note: String, kind: Kind, in lib: Library = .shared) -> Result<Draft, Claude.Failure> {
        let settings = lib.loadSettings()
        let started = Date()
        let result = Claude.run(prompt: prompt(note, kind: kind, settings: settings), schema: schema, job: settings.job("write"),
                                settings: settings, cwd: lib.root, timeout: timeout)
        switch result {
        case .success(let obj):
            let title = clean(obj["title"] as? String ?? "", name: settings.name)
            let why = clean(obj["why"] as? String ?? "", name: settings.name)
            let k = (obj["kind"] as? String).flatMap(Kind.init(rawValue:)).flatMap { $0.isOwn ? $0 : nil } ?? kind
            guard !title.isEmpty else { return .failure(.failed("")) }
            return .success(Draft(title: String(title.prefix(120)), why: why, kind: k))
        case .failure(let f):
            if Date().timeIntervalSince(started) >= timeout - 0.5 { return .failure(.failed("timeout")) }
            return .failure(f)
        }
    }

    /// A global CLAUDE.md may ask Claude to start replies with the user's name; a field must never carry that.
    public static func clean(_ s: String, name: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // The name in Settings, and the Mac account's first name in case Settings has none.
        for n in [name, NSFullUserName().split(separator: " ").first.map(String.init) ?? ""] where !n.isEmpty {
            guard let r = t.range(of: "\(n), ", options: [.anchored, .caseInsensitive]) else { continue }
            t.removeSubrange(r)
            return t.prefix(1).uppercased() + t.dropFirst()
        }
        return t
    }

    static func prompt(_ note: String, kind: Kind, settings: SiftSettings) -> String {
        """
        \(settings.who.prefix(1).uppercased() + settings.who.dropFirst()) typed a rough note into Sift, their personal inbox, and asked you to make it a clear \
        Item before they save it. They picked \(kind == .problem ? "Problem" : "Idea").
        - Problem: a small everyday annoyance they noticed, before any solution exists.
        - Idea: a possible solution or product.

        Return:
        - title: one clear line, at most 70 characters, sentence case, no emoji, no ending period. Keep their \
        words and meaning; fix spelling and grammar; add no facts they did not write.
        - why: one plain sentence on why it matters to them, built only from what they wrote.
        - kind: problem or idea. Keep their pick unless the note is plainly the other.
        The fields are saved as they are: no greeting, and don't address them.

        <note>
        \(note)
        </note>
        """
    }

    static let schema = """
    {"type":"object","properties":{"title":{"type":"string"},"why":{"type":"string"},\
    "kind":{"type":"string","enum":["problem","idea"]}},"required":["title","why","kind"]}
    """
}
