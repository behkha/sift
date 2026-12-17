import Foundation

/// What an Item is about, when the user says so: a folder on this Mac or a GitHub repo.
/// Stored as one string in `project:`: `~/Programming/sift` or `owner/repo`.
public enum Project: Hashable, Sendable, Identifiable {
    /// Absolute path.
    case folder(String)
    /// `owner/repo`.
    case github(String)

    /// Reads a path, a file URL, a GitHub link (https or ssh) or `owner/repo`.
    public init?(_ raw: String) {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("file://"), let u = URL(string: s) { self.init(u.path(percentEncoded: false)); return }
        if s.hasPrefix("/") || s.hasPrefix("~") {
            let path = ((s as NSString).expandingTildeInPath as NSString).standardizingPath
            guard path.hasPrefix("/"), path != "/" else { return nil }
            self = .folder(path); return
        }
        if let m = s.firstMatch(of: #/^(?:(?:https?://)?(?:www\.)?github\.com/|(?:ssh://)?git@github\.com[:/])?([A-Za-z0-9][A-Za-z0-9-]*)/([A-Za-z0-9._-]+)(?:[/?\#].*)?$/#) {
            var repo = String(m.2)
            if repo.hasSuffix(".git") { repo = String(repo.dropLast(4)) }
            guard !repo.isEmpty, repo != ".", repo != ".." else { return nil }
            self = .github("\(m.1)/\(repo)"); return
        }
        return nil
    }

    /// As stored in the Item file. Also the identity.
    public var id: String {
        switch self {
        case .folder(let p): (p as NSString).abbreviatingWithTildeInPath
        case .github(let r): r
        }
    }

    public var name: String {
        switch self {
        case .folder(let p): (p as NSString).lastPathComponent
        case .github(let r): r
        }
    }

    /// Where it is: the parent folder, or GitHub.
    public var place: String {
        switch self {
        case .folder(let p): ((p as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
        case .github: "GitHub"
        }
    }

    public var url: URL? {
        switch self {
        case .folder(let p): URL(fileURLWithPath: p, isDirectory: true)
        case .github(let r): URL(string: "https://github.com/\(r)")
        }
    }

    // MARK: Suggestions

    /// Folders the user runs Claude Code in, from each account's own project list. Local files only.
    public static func claudeFolders() -> [Project] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var found: [(path: String, at: Date)] = []
        for account in ClaudeAccount.all() {
            let file = (account.configDir ?? home) + "/.claude.json"
            guard let data = fm.contents(atPath: file),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let projects = obj["projects"] as? [String: Any] else { continue }
            for path in projects.keys where path != home && path.hasPrefix(home + "/") && !path.contains("/.") {
                var dir: ObjCBool = false
                guard !found.contains(where: { $0.path == path }), fm.fileExists(atPath: path, isDirectory: &dir), dir.boolValue else { continue }
                let at = (try? fm.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? .distantPast
                found.append((path, at))
            }
        }
        return found.sorted { $0.at > $1.at }.map { .folder($0.path) }
    }

    /// The user's own GitHub repos through `gh`, most recently pushed first. Empty without `gh` or a login.
    public static func githubRepos() -> [Project] {
        guard let gh = Shell.which("gh") else { return [] }
        let r = Shell.run(gh, ["repo", "list", "--limit", "100", "--json", "nameWithOwner"], timeout: 15)
        guard r.status == 0, let arr = try? JSONSerialization.jsonObject(with: Data(r.stdout.utf8)) as? [[String: Any]] else { return [] }
        return arr.compactMap { ($0["nameWithOwner"] as? String).map(Project.github) }
    }
}
