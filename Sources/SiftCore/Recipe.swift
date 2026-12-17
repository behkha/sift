import Foundation

/// When Sift writes a Brief by itself.
public enum Schedule: String, CaseIterable, Codable, Sendable {
    case sunday, monday, tuesday, wednesday, thursday, friday, saturday
    case day
    /// Only when asked ("Write now").
    case never

    /// Reads after "written": "every Sunday", "every day", "when I ask".
    public var phrase: String {
        switch self {
        case .day: "every day"
        case .never: "when I ask"
        default: "every \(rawValue.prefix(1).uppercased() + rawValue.dropFirst())"
        }
    }

    public func includes(_ date: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .day: true
        case .never: false
        default: Schedule.allCases.firstIndex(of: self) == calendar.component(.weekday, from: date) - 1
        }
    }
}

/// What a Brief reads from: an Intent, or the user's own Problems or Ideas.
public enum Feed: Hashable, Sendable, Identifiable {
    case intent(Intent), problems, ideas

    public static let all: [Feed] = Intent.allCases.map(Feed.intent) + [.problems, .ideas]

    public var id: String {
        switch self {
        case .intent(let i): i.rawValue
        case .problems: "problems"
        case .ideas: "ideas"
        }
    }

    public init?(_ id: String) {
        guard let f = Feed.all.first(where: { $0.id == id.lowercased() }) else { return nil }
        self = f
    }

    public var title: String {
        switch self {
        case .intent(let i): i.title
        case .problems: "Problems"
        case .ideas: "Ideas"
        }
    }

    public func holds(_ item: Item) -> Bool {
        switch self {
        case .intent(let i): item.intent == i
        case .problems: item.kind == .problem
        case .ideas: item.kind == .idea
        }
    }
}

/// How one kind of Brief is made (`~/Sift/recipes/<id>.md`): frontmatter, then the instructions as plain markdown.
/// Every Brief names its Recipe in `kind`. The project brief has no Recipe: it is written from one build Item.
public struct Recipe: Identifiable, Hashable, Sendable {
    /// File name without extension; stable when the Recipe is renamed.
    public var id: String
    public var name: String
    public var from: [Feed]
    /// Only Items saved in the last `days`; nil for any time.
    public var days: Int?
    public var every: Schedule
    /// Place in the sidebar. The first one fills Today.
    public var order: Int
    public var instructions: String

    public init(id: String, name: String, from: [Feed], days: Int? = nil, every: Schedule, order: Int = 0, instructions: String) {
        self.id = id; self.name = name; self.from = from; self.days = days
        self.every = every; self.order = order; self.instructions = instructions
    }

    /// "Know, Read" or "Know, Read and 3 more".
    public var fromPhrase: String {
        let names = Feed.all.filter(from.contains).map(\.title)
        return names.count > 4 ? "\(names.prefix(3).joined(separator: ", ")) and \(names.count - 3) more" : names.joined(separator: ", ")
    }

    public static func daysPhrase(_ days: Int?) -> String { days.map { $0 == 1 ? "last day" : "last \($0) days" } ?? "any time" }

    /// The Items this Brief is written from, newest first.
    public func pool(_ all: [Item], now: Date = Date()) -> [Item] {
        all.filter { item in
            guard from.contains(where: { $0.holds(item) }) else { return false }
            if let days, now.timeIntervalSince(item.created) > Double(days) * 86400 { return false }
            switch item.status {
            case .sorted, .triage: return true
            case .new: return item.kind.isOwn
            // A look back at the week includes what was read since; an open-ended list holds only what is left.
            case .done: return days != nil
            case .dropped: return false
            }
        }.sorted { $0.created > $1.created }
    }

    // MARK: File

    public func markdown() -> String {
        var s = "---\nname: \(Frontmatter.quote(name))\nfrom: [\(from.map { Frontmatter.quote($0.id) }.joined(separator: ", "))]\n"
        if let days { s += "days: \(days)\n" }
        s += "every: \(every.rawValue)\norder: \(order)\n---\n\n\(instructions.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        return s
    }

    public static func parse(id: String, text: String) -> Recipe? {
        guard let (map, body) = Frontmatter.split(text) else { return nil }
        let from = Frontmatter.list(map["from"]).compactMap(Feed.init)
        return Recipe(id: id, name: map["name"].map(Frontmatter.unquote) ?? id,
                      from: from.isEmpty ? Feed.all : from,
                      days: map["days"].flatMap { Int(Frontmatter.unquote($0)) }.flatMap { $0 > 0 ? $0 : nil },
                      every: map["every"].flatMap { Schedule(rawValue: Frontmatter.unquote($0).lowercased()) } ?? .never,
                      order: map["order"].flatMap { Int($0) } ?? Int.max, instructions: body)
    }

    // MARK: Templates

    /// Copied into a new library once. After that they are the user's, like any other Recipe.
    public static let starters: [Recipe] = [
        Recipe(id: "weekly", name: "What’s new this week", from: [.intent(.know), .intent(.read)], days: 7, every: .sunday, order: 0,
               instructions: """
               Merge Items about the same event into one section. Lead with what matters most to me. 3 to 7 sections.
               """),
        Recipe(id: "small-bets", name: "Weekend projects", from: [.problems, .ideas, .intent(.try), .intent(.reference)], every: .sunday, order: 1,
               instructions: """
               Pair my Problems and Ideas with tools I already saved into projects that fit in one weekend. 1 to 3 sections, \
               best first.

               Title: the project in a few words. Body: the Problem in my words, which saved Items cover which part, and what \
               to cut so it fits. Prefer small, boring and useful.
               """),
        Recipe(id: "try-queue", name: "What to try next", from: [.intent(.try)], every: .sunday, order: 2,
               instructions: """
               Order these by what is most useful to try next: fit with what I work on, effort, freshness. Up to 7 sections, \
               one Item each. Title: the Item's title. Body: one short line on why now.
               """),
    ]

    public static let templates: [Recipe] = starters + [
        Recipe(id: "reading-list", name: "Reading list", from: [.intent(.read)], every: .saturday,
               instructions: "Pick the 5 things most worth reading in full. Body: what I will know after reading it, and how long it takes."),
        Recipe(id: "blank", name: "", from: [.intent(.know), .intent(.read)], days: 7, every: .never, instructions: ""),
    ]
}

extension Library {
    public func loadRecipes() -> [Recipe] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: recipes.path)) ?? []
        return names.filter { $0.hasSuffix(".md") }.compactMap { name in
            guard let t = try? String(contentsOf: recipes.appending(path: name), encoding: .utf8) else { return nil }
            return Recipe.parse(id: String(name.dropLast(3)), text: t)
        }.sorted { $0.order != $1.order ? $0.order < $1.order : $0.id < $1.id }
    }

    public func url(recipe id: String) -> URL { recipes.appending(path: "\(id).md") }

    public func save(_ recipe: Recipe) {
        try? recipe.markdown().write(to: url(recipe: recipe.id), atomically: true, encoding: .utf8)
        commit("Recipe \(recipe.id)")
    }

    /// A free id for a new Recipe. Skips ids old Briefs still carry, so a new Recipe never shows another one's Briefs,
    /// and the names `sift://open?section=` already uses.
    public func newRecipeID(name: String) -> String {
        let taken = Set(loadRecipes().map(\.id) + loadBriefs().map(\.kind)
            + Feed.all.map(\.id) + ["today", "triage", "settings", "ref", Brief.project])
        let base = Self.slug(name)
        var id = base, n = 2
        while taken.contains(id) { id = "\(base)-\(n)"; n += 1 }
        return id
    }
}
