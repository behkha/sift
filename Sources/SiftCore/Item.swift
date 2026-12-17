import Foundation

/// What an Item is.
public enum Kind: String, CaseIterable, Codable, Sendable {
    case post, article, repo, video, prompt, skill, docs, problem, idea, link

    public var title: String {
        switch self {
        case .docs: "Docs"
        default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    public var isOwn: Bool { self == .problem || self == .idea }
}

/// Where an Item came from.
public enum Source: String, Codable, Sendable {
    case x, web, github, you

    public var title: String {
        switch self {
        case .x: "X"
        case .web: "Web"
        case .github: "GitHub"
        case .you: "You"
        }
    }
}

/// Lifecycle of an Item file.
public enum Status: String, Codable, Sendable {
    /// Captured, not sorted yet.
    case new
    /// Sorted with confidence; lives in its Intent.
    case sorted
    /// Waiting for the user in Triage (unsure, or "keep or drop" at 60 days).
    case triage
    /// Done per its Intent (know Items reach it by Expiry).
    case done
    /// Dropped in Triage. The file stays; git keeps history.
    case dropped
}

public struct Item: Identifiable, Hashable, Sendable {
    /// File name without extension; stable.
    public var id: String
    public var title: String
    public var kind: Kind
    /// The id of its Intent (`intents/<id>.md`). Kept as written even when no such file exists.
    public var intent: String?
    public var source: Source
    public var url: String?
    public var author: String?
    public var tags: [String] = []
    /// One sentence: why it matters to the user.
    public var why: String = ""
    /// AI summary shown in the detail pane.
    public var summary: String = ""
    /// The next step.
    public var next: String = ""
    /// The next step as a title, verb first, at most 8 words (`do:` in the file): what Today and an Intent's page show.
    public var step: String = ""
    /// About how long the step takes: 5, 10, 15, 30, 45, 60 or 120.
    public var minutes: Int?
    /// A command to try/install; always shown and confirmed first.
    public var command: String?
    /// Scope Guard note on build Items.
    public var scopeGuard: String?
    public var status: Status = .new
    public var confidence: Double?
    /// Second-best Intent id when unsure.
    public var alt: String?
    /// Triage reason shown on the card ("Sift thinks Try, maybe Read.").
    public var unsure: String?
    public var story: String?
    /// Related Item ids ("Goes with").
    public var related: [String] = []
    /// The folder or GitHub repo it is about, when the user set one.
    public var project: Project?
    public var created: Date
    public var sorted: Date?
    public var touched: Date?
    public var doneAt: Date?
    /// The first Start.
    public var started: Date?
    /// One line on what came of it, set with Done.
    public var outcome: String?
    /// Fetched source text (markdown body).
    public var body: String = ""

    public init(id: String, title: String, kind: Kind, source: Source, created: Date = Date()) {
        self.id = id
        self.title = title
        self.kind = kind
        self.source = source
        self.created = created
    }

    public var isOpen: Bool { status == .sorted || status == .triage || status == .new }

    /// The main-window list that shows this Item: Triage, or its Intent (`intents` are the ids that have a file).
    /// An Item whose Intent has no file waits in Triage. nil for Done, dropped and not-yet-sorted links.
    public func home(in intents: Set<String>) -> String? {
        switch status {
        case .done, .dropped: return nil
        case .triage: return "triage"
        case .sorted: return intent.map { intents.contains($0) ? $0 : "triage" } ?? "triage"
        // Captured as a Problem or Idea, or given an Intent before sorting: its list shows it at once.
        case .new: return intent.flatMap { intents.contains($0) ? $0 : nil }
        }
    }

    /// Waits for the user in Triage: unsure, keep-or-drop, or its Intent has no file.
    public func needsTriage(_ intents: Set<String>) -> Bool {
        status == .triage || (status == .sorted && !intents.contains(intent ?? ""))
    }

    /// Host for display, e.g. "github.com/mattpocock/skills".
    public var displayURL: String? {
        guard let url, let u = URL(string: url), let host = u.host() else { return nil }
        let h = host.replacingOccurrences(of: "www.", with: "")
        let path = u.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if source == .github, !path.isEmpty { return "\(h)/\(path)" }
        return h
    }
}
