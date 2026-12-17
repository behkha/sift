import Foundation

/// What the user means to do with an Item. Every sorted Item has exactly one.
public enum Intent: String, CaseIterable, Codable, Sendable, Identifiable {
    case read, `try`, build, know, reference
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .read: "Read"
        case .try: "Try"
        case .build: "Build"
        case .know: "Know"
        case .reference: "Reference"
        }
    }

    /// Short label for the Triage buttons ("Ref").
    public var shortTitle: String { self == .reference ? "Ref" : title }

    public var symbol: String {
        switch self {
        case .read: "book"
        case .try: "flask"
        case .build: "hammer"
        case .know: "newspaper"
        case .reference: "bookmark"
        }
    }

    /// Triage key, 1-5.
    public var key: Int { (Intent.allCases.firstIndex(of: self) ?? 0) + 1 }

    public init?(loose: String) {
        let s = loose.lowercased().trimmingCharacters(in: .whitespaces)
        if s == "ref" { self = .reference; return }
        self.init(rawValue: s)
    }
}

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
    public var intent: Intent?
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
    /// A command to try/install; always shown and confirmed first.
    public var command: String?
    /// Scope Guard note on build Items.
    public var scopeGuard: String?
    public var status: Status = .new
    public var confidence: Double?
    /// Second-best Intent when unsure.
    public var alt: Intent?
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

    /// The main-window list that shows this Item: problems or ideas for the user's own, else triage or its Intent.
    /// nil for Done, dropped and not-yet-sorted Items, which no list shows.
    public var home: String? {
        switch (status, kind, intent) {
        case (.done, _, _), (.dropped, _, _): nil
        case (_, .problem, _): "problems"
        case (_, .idea, _): "ideas"
        case (.triage, _, _): "triage"
        case (.sorted, _, let i?): i.rawValue
        default: nil
        }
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
