import Foundation

/// Model and effort for one AI job (`claude -p --model … --effort …`).
public struct Job: Codable, Sendable, Equatable {
    /// An alias (`sonnet`, always the newest) or a full model id.
    public var model: String
    public var effort: String

    public init(model: String, effort: String) { self.model = model; self.effort = effort }

    public static let models = ["haiku", "sonnet", "opus", "fable"]
    public static let efforts = ["low", "medium", "high", "xhigh", "max"]

    /// "sonnet" → "Sonnet", "claude-sonnet-5-5" → "Sonnet 5.5", anything else as it is.
    public static func title(model: String) -> String {
        if models.contains(model) { return model.capitalized }
        guard let m = model.firstMatch(of: #/^claude-([a-z]+)-(\d+)(?:-(\d{1,2}))?$/#) else { return model }
        return "\(m.1.capitalized) \(m.2)" + (m.3.map { ".\($0)" } ?? "")
    }

    public static func title(effort: String) -> String { effort == "xhigh" ? "Extra high" : effort.capitalized }
}

public enum Appearance: String, Codable, Sendable, CaseIterable {
    case system, light, dark
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// `~/Sift/settings.json`: the one settings file, readable by Claude Code too.
public struct SiftSettings: Codable, Sendable, Equatable {
    public var jobs: [String: Job] = [
        "sort": Job(model: "sonnet", effort: "medium"),
        "brief": Job(model: "opus", effort: "medium"),
        // ⌘↩ in the capture panel: fast, because the user is waiting.
        "write": Job(model: "haiku", effort: "low"),
    ]
    public var appearance: Appearance = .system
    /// Seconds to wait after the last capture before a sorting batch runs.
    public var sortDelaySeconds: Double = 60
    /// Below this confidence an Item goes to Triage.
    public var triageBelow: Double = 0.7
    public var knowExpiryDays: Int = 30
    public var keepOrDropDays: Int = 60
    /// Absolute path to `claude`; found automatically when nil.
    public var claudePath: String?
    /// The Claude Code account the AI jobs run as: its config folder (`CLAUDE_CONFIG_DIR`).
    /// nil means the default login (`~/.claude`, variable unset).
    public var claudeConfigDir: String?

    /// What Claude calls the user, and what it should know about them. Both go into every prompt.
    public var name: String = ""
    public var about: String = ""

    public init() {}

    /// The user in a prompt: their name, or "the user".
    public var who: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? "the user" : name.trimmingCharacters(in: .whitespaces) }

    var aboutPrompt: String {
        let t = about.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "" : "About \(who), in their own words: \(t)\n"
    }

    public func job(_ name: String) -> Job {
        jobs[name] ?? SiftSettings().jobs[name] ?? Job(model: "sonnet", effort: "medium")
    }

    // Tolerate missing keys so the file can stay short.
    public init(from decoder: Decoder) throws {
        let d = SiftSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        jobs = d.jobs.merging((try? c.decode([String: Job].self, forKey: .jobs)) ?? [:]) { $1 }
        appearance = (try? c.decode(Appearance.self, forKey: .appearance)) ?? d.appearance
        sortDelaySeconds = (try? c.decode(Double.self, forKey: .sortDelaySeconds)) ?? d.sortDelaySeconds
        triageBelow = (try? c.decode(Double.self, forKey: .triageBelow)) ?? d.triageBelow
        knowExpiryDays = (try? c.decode(Int.self, forKey: .knowExpiryDays)) ?? d.knowExpiryDays
        keepOrDropDays = (try? c.decode(Int.self, forKey: .keepOrDropDays)) ?? d.keepOrDropDays
        name = (try? c.decode(String.self, forKey: .name)) ?? d.name
        about = (try? c.decode(String.self, forKey: .about)) ?? d.about
        claudePath = try? c.decode(String.self, forKey: .claudePath)
        claudeConfigDir = try? c.decode(String.self, forKey: .claudeConfigDir)
    }
}
