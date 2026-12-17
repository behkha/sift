import Foundation

/// A Claude Code login on this Mac: one config folder (`CLAUDE_CONFIG_DIR`) holding its own `.claude.json`.
public struct ClaudeAccount: Hashable, Sendable, Identifiable {
    /// nil for the default login (`~/.claude`, run with the variable unset).
    public var configDir: String?
    public var name: String
    public var id: String { configDir ?? "" }

    public init(configDir: String?, name: String) {
        self.configDir = configDir
        self.name = name
    }

    /// The default login, then every `~/.claude-*` and `~/.claude-workspaces/*` folder that holds a `.claude.json`.
    public static func all() -> [ClaudeAccount] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let workspaces = home.appendingPathComponent(".claude-workspaces")
        var dirs = ((try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(".claude-") && $0 != workspaces }
        dirs += (try? fm.contentsOfDirectory(at: workspaces, includingPropertiesForKeys: nil)) ?? []
        let found = dirs
            .filter { fm.fileExists(atPath: $0.appendingPathComponent(".claude.json").path) }
            .map { ClaudeAccount(configDir: $0.path, name: name(of: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return [ClaudeAccount(configDir: nil, name: "Default")] + found
    }

    /// Shown under the name: `~/.claude-work`.
    public var path: String { ((configDir ?? "~/.claude") as NSString).abbreviatingWithTildeInPath }

    /// Signs this account in from Terminal.
    public var loginCommand: String {
        configDir.map { "CLAUDE_CONFIG_DIR=\(Self.shell($0)) claude auth login" } ?? "claude auth login"
    }

    public static let installCommand = "curl -fsSL https://claude.ai/install.sh | bash"

    /// The folder a new account called `name` gets: `~/.claude-<name>`.
    public static func new(_ name: String) -> ClaudeAccount {
        let slug = Library.slug(name, max: 30)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ClaudeAccount(configDir: "\(home)/.claude-\(slug)", name: slug)
    }

    /// `~/plain/path` where a shell expands it safely, else the whole path in single quotes.
    static func shell(_ path: String) -> String {
        let short = (path as NSString).abbreviatingWithTildeInPath
        if short.wholeMatch(of: #/~?[A-Za-z0-9\/._-]+/#) != nil { return short }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public enum Login: Equatable, Sendable {
        case signedIn(email: String?, plan: String?)
        case signedOut
        /// Claude Code is missing or too old to say.
        case unknown
    }

    /// Asks `claude auth status`, which spends no tokens. Blocks: call it off the main actor.
    public func login(settings: SiftSettings) -> Login {
        guard let exe = settings.claudePath ?? Shell.which("claude") else { return .unknown }
        let r = Shell.run(exe, ["auth", "status"], env: configDir.map { ["CLAUDE_CONFIG_DIR": $0] } ?? [:], timeout: 15)
        guard let obj = Claude.parseJSON(r.stdout), let on = obj["loggedIn"] as? Bool else { return .unknown }
        guard on else { return .signedOut }
        return .signedIn(email: obj["email"] as? String, plan: (obj["subscriptionType"] as? String)?.capitalized)
    }

    private static func name(of dir: URL) -> String {
        let n = dir.lastPathComponent
        return n.hasPrefix(".claude-") ? String(n.dropFirst(".claude-".count)) : n
    }
}
