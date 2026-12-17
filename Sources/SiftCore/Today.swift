import Foundation

/// Today's picks (CONTRACT §3): at most three Items to start, chosen on this Mac with no tokens and no waiting, and kept
/// for the day in `.sift/today.json` (not git-tracked: it is a view, not the user's data).
public struct Today: Codable, Sendable, Equatable {
    /// `yyyy-MM-dd` of the day these picks are for.
    public var date: String = ""
    /// Minutes the user said they have; nil for any time.
    public var budget: Int?
    /// The day's picks in order, finished ones included (they stay until midnight).
    public var picks: [String] = []
    /// Passed on today ("Not today"): not picked again until tomorrow.
    public var skipped: [String] = []
    /// How often each Item was passed on, over all days. The third time sends it to Triage.
    public var passes: [String: Int] = [:]
    /// Claude's one line per pick, written once a day in the background.
    public var lines: [String: String] = [:]

    public init() {}

    public static let most = 3
    /// "I have …": the choices, in minutes; nil is any time.
    public static let budgets: [Int?] = [5, 15, 30, 60, nil]

    public static func budgetTitle(_ m: Int?) -> String {
        switch m {
        case nil: "any time"
        case 60?: "an hour"
        case let m?: "\(m) min"
        }
    }

    static func day(_ d: Date) -> String { Library.dayFormatter.string(from: d) }

    // MARK: Choosing

    /// Items Today may pick: sorted, in an Intent you start.
    public static func candidates(_ items: [Item], intents: [Intent]) -> [Item] {
        let startable = Set(intents.filter(\.canStart).map(\.id))
        return items.filter { $0.status == .sorted && startable.contains($0.intent ?? "") }
    }

    /// Started and not finished first, then a local score: the user's own words, a Project, saved this week, short.
    static func ranked(_ items: [Item], now: Date) -> [Item] {
        func score(_ i: Item) -> Int {
            var s = 0
            if i.source == .you { s += 3 }
            if i.project != nil { s += 2 }
            if now.timeIntervalSince(i.created) < 7 * 86400 { s += 2 }
            if let m = i.minutes, m <= 15 { s += 1 }
            if !i.step.isEmpty { s += 1 }
            return s
        }
        return items.sorted {
            if ($0.started != nil) != ($1.started != nil) { return $0.started != nil }
            let a = score($0), b = score($1)
            return a != b ? a > b : $0.created > $1.created
        }
    }

    /// The minutes an Item counts against the budget (unknown: 15).
    static func cost(_ i: Item) -> Int { i.minutes ?? 15 }

    /// Brings the day up to date: a new day starts fresh; picks that were finished today stay, open ones that left
    /// (dropped, moved, deleted) go, and empty places fill from the ranked candidates, one per Intent while others
    /// exist, so the open picks fit in the budget.
    public func refreshed(items: [Item], intents: [Intent], now: Date = Date()) -> Today {
        var t = self
        let today = Self.day(now)
        if t.date != today {
            t.date = today
            t.picks = []
            t.skipped = []
            t.lines = [:]
            t.budget = nil
        }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let open = Self.candidates(items, intents: intents)
        let openIDs = Set(open.map(\.id))
        // Keep: finished today, or still open, still fits.
        var spent = 0
        t.picks = t.picks.filter { id in
            guard let i = byID[id] else { return false }
            if Self.finishedToday(i, now: now) { return true }
            guard openIDs.contains(id), !t.skipped.contains(id) else { return false }
            // Something already started stays, whatever the time.
            if i.started == nil, let b = t.budget, spent + Self.cost(i) > b { return false }
            spent += Self.cost(i)
            return true
        }
        // Started and not finished comes first while it can be started and was not passed on today: it takes the place
        // of the last unstarted open pick. Never more than three open picks: with more started than that, the newest.
        let started = open.filter { $0.started != nil && !t.skipped.contains($0.id) && !t.picks.contains($0.id) }
            .sorted { ($0.started ?? .distantPast) > ($1.started ?? .distantPast) }
        for s in started {
            let openPicks = t.picks.filter { id in byID[id].map { !Self.finishedToday($0, now: now) } ?? false }
            if let last = openPicks.last(where: { byID[$0]?.started == nil }), t.picks.count >= Self.most {
                t.picks.removeAll { $0 == last }
            } else if openPicks.count >= Self.most {
                func began(_ id: String) -> Date { byID[id]?.started ?? .distantPast }
                guard let oldest = openPicks.min(by: { began($0) < began($1) }), began(oldest) < (s.started ?? .distantPast) else { break }
                t.picks.removeAll { $0 == oldest }
            }
            t.picks.append(s.id)
        }
        // Open started ones first, then the other open ones, finished ones last (their order is kept within each).
        func rank(_ id: String) -> Int {
            guard let i = byID[id] else { return 3 }
            if Self.finishedToday(i, now: now) { return 2 }
            return i.started != nil ? 0 : 1
        }
        t.picks = t.picks.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        let finished = t.picks.filter { byID[$0].map { Self.finishedToday($0, now: now) } ?? false }.count
        var room = Self.most - t.picks.count
        guard room > 0 else { return t }
        // A day with all its picks done stays done: no new ones once the user finished three.
        if finished >= Self.most { return t }
        let pool = Self.ranked(open.filter { !t.picks.contains($0.id) && !t.skipped.contains($0.id) }, now: now)
        var used = Set(t.picks.compactMap { byID[$0]?.intent })
        var chosen: [String] = []
        for pass in 0..<2 where room > 0 {
            for i in pool where room > 0 && !chosen.contains(i.id) {
                // First pass: one per Intent. Second: any, when too few Intents have something.
                if pass == 0, used.contains(i.intent ?? "") { continue }
                if let b = t.budget, spent + Self.cost(i) > b { continue }
                chosen.append(i.id)
                used.insert(i.intent ?? "")
                spent += Self.cost(i)
                room -= 1
            }
        }
        t.picks += chosen
        return t
    }

    static func finishedToday(_ i: Item, now: Date) -> Bool {
        i.status == .done && i.doneAt.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false
    }

    /// The title that counts the day: "Three for today" … "Done for today", or "Nothing to start".
    public func title(items: [Item], now: Date = Date()) -> String {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let open = picks.filter { byID[$0].map { !Self.finishedToday($0, now: now) } ?? false }.count
        if open == 0 { return picks.isEmpty ? "Nothing to start" : "Done for today" }
        return ["One", "Two", "Three"][min(open, 3) - 1] + " for today"
    }

    // MARK: File

    public static func url(in lib: Library) -> URL { lib.stateDir.appending(path: "today.json") }

    public static func load(in lib: Library) -> Today {
        guard let d = try? Data(contentsOf: url(in: lib)), let t = try? JSONDecoder().decode(Today.self, from: d) else { return Today() }
        return t
    }

    public func save(in lib: Library) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: lib.stateDir, withIntermediateDirectories: true)
        if let d = try? enc.encode(self) { try? d.write(to: Self.url(in: lib), options: .atomic) }
    }
}
