import Foundation

/// One turn of a conversation as saved: the user's words, Claude's answer, or the Intent's Start text (sent, not shown).
public struct ChatTurn: Hashable, Sendable {
    public enum Role: String, Sendable { case you, claude, start }
    public var role: Role
    public var text: String
    public init(_ role: Role, _ text: String) { self.role = role; self.text = text }
}

/// A conversation on disk (ADR 0007): `chats/<item id>.md` for an Item, `chats/<yyyy-mm-dd>.md` for the library that day.
/// Frontmatter, then `## You`, `## Claude` and `## Start` sections. Plain markdown, git-tracked, readable by Claude Code.
public enum ChatStore {
    public static func url(_ key: String, in lib: Library) -> URL { lib.chats.appending(path: "\(key).md") }

    public static func load(_ key: String, in lib: Library) -> [ChatTurn] {
        guard let text = try? String(contentsOf: url(key, in: lib), encoding: .utf8) else { return [] }
        let body = Frontmatter.split(text)?.body ?? text
        var turns: [ChatTurn] = []
        var role: ChatTurn.Role?
        var lines: [String] = []
        func flush() {
            if let role { turns.append(ChatTurn(role, lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))) }
            lines = []
        }
        for l in body.components(separatedBy: "\n") {
            switch l {
            case "## You": flush(); role = .you
            case "## Claude": flush(); role = .claude
            case "## Start": flush(); role = .start
            default: lines.append(l)
            }
        }
        flush()
        return turns.filter { !$0.text.isEmpty }
    }

    /// Writes the whole conversation; an empty one removes the file.
    public static func save(_ turns: [ChatTurn], key: String, about: String, in lib: Library) {
        let u = url(key, in: lib)
        try? FileManager.default.createDirectory(at: lib.chats, withIntermediateDirectories: true)
        guard !turns.isEmpty else {
            if FileManager.default.fileExists(atPath: u.path) { _ = lib.remove(u) }
            return
        }
        var s = "---\nabout: \(Frontmatter.quote(about))\nupdated: \(Frontmatter.iso.string(from: Date()))\n---\n"
        for t in turns {
            // A heading line inside a message would split it on reading: indent it by one space.
            let text = t.text.components(separatedBy: "\n").map { $0.hasPrefix("## ") ? " " + $0 : $0 }.joined(separator: "\n")
            s += "\n## \(t.role == .you ? "You" : t.role == .claude ? "Claude" : "Start")\n\n\(text)\n"
        }
        lib.queueWrite(s, to: u)
        lib.commit("Chat \(key)")
    }
}
