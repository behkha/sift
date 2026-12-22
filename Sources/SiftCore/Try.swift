import Foundation

/// A day as well as it is known: "2024", "2024-02" or "2024-02-18" (ADR 0008). People remember a year, not a date.
public struct LooseDate: Hashable, Sendable {
    public let raw: String
    let year: Int, month: Int?, day: Int?

    public init?(_ s: String) {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard (1...3).contains(parts.count), parts[0].count == 4, let y = Int(parts[0]), y > 1900 else { return nil }
        let rest = parts.dropFirst().map { $0.count == 2 ? Int($0) : nil }
        guard !rest.contains(where: { $0 == nil }) else { return nil }
        let m = rest.first ?? nil, d = rest.count > 1 ? rest[1] : nil
        if let m, !(1...12).contains(m) { return nil }
        if let d, !(1...31).contains(d) { return nil }
        raw = s; year = y; month = m; day = d
    }

    public init(day date: Date) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        year = c.year!; month = c.month; day = c.day
        raw = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// As someone types it: "2023", "March 2023", "Mar 2023", "03/2023", "2023-03". nil when there is no year in it, or
    /// it lies ahead.
    public init?(typed: String, now: Date = Date()) {
        let s = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        var found = LooseDate(s)
        // Written as 2023-13-45: a slip, not a year with words around it.
        if found == nil, s.contains(#/^\d{4}-\d/#) { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        for locale in [Locale(identifier: "en_US_POSIX"), .current] where found == nil {
            f.locale = locale
            for (format, length) in [("d MMMM yyyy", 10), ("d MMM yyyy", 10), ("MMMM d, yyyy", 10), ("MMMM yyyy", 7), ("MMM yyyy", 7), ("M/yyyy", 7), ("yyyy MMMM", 7)] where found == nil {
                f.dateFormat = format
                found = f.date(from: s).flatMap { LooseDate(String(LooseDate(day: $0).raw.prefix(length))) }
            }
        }
        if found == nil, let y = s.firstMatch(of: #/\b(19|20)\d\d\b/#) { found = LooseDate(String(y.0)) }
        guard let d = found, d.month == nil ? d.year <= Calendar(identifier: .gregorian).component(.year, from: now) : d.date <= now else { return nil }
        self = d
    }

    /// Where it sits on a time axis: a year alone counts from its middle, a month from its first day.
    public var date: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month ?? 7, day: day ?? 1)) ?? .distantPast
    }

    /// "2024", "February 2024": the day is never needed on screen.
    public var title: String {
        guard month != nil else { return "\(year)" }
        return date.formatted(.dateTime.month(.wide).year())
    }
}

/// One dated attempt at an Item and what happened, one string of the tries list: "2024-02 no One word in four came out wrong."
public struct Try: Hashable, Sendable {
    public enum Result: String, Sendable {
        case works, no
        /// Dropped without trying: a no with zero tries.
        case skip
    }

    /// nil: nobody knows when.
    public var date: LooseDate?
    public var result: Result
    public var words: String

    public init(date: LooseDate?, result: Result, words: String = "") {
        self.date = date; self.result = result; self.words = words
    }

    public init?(_ raw: String) {
        let parts = raw.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2, let r = Result(rawValue: parts[1].lowercased()) else { return nil }
        let d = LooseDate(parts[0])
        guard d != nil || parts[0] == "?" else { return nil }
        date = d; result = r; words = parts.count > 2 ? parts[2] : ""
    }

    public var raw: String {
        "\(date?.raw ?? "?") \(result.rawValue)" + (words.isEmpty ? "" : " \(words)")
    }
}

/// How a try ends. One action everywhere: the window, the menu bar, chat and Claude Code.
public enum Verdict: String, CaseIterable, Sendable {
    case works, no, never
    /// Dropped without trying.
    case skip
}

/// What Claude does on Try again. Fixed here: a no has no Intent of its own to say it.
public enum Retest {
    public static let start = """
    I ruled this out and want to try it again. Repeat the test that failed, in the smallest version that can still fail: \
    exact steps, one at a time, on my Mac when it is something for a Mac. Show any command before I run it, and wait for \
    me after each step. Before the first step, say in one line what result would mean my no was out of date.
    """
}

/// What an Item is to the user, whatever words its file uses.
public enum ItemState: String, CaseIterable, Sendable {
    case new, triage, untried, works, no, never
    /// News that went away by itself.
    case expired
    /// Dropped from an Intent without Start text (Know, Reference): something kept, never something tried.
    case gone
}

public extension Item {
    var state: ItemState {
        switch status {
        case .new: .new
        case .triage: .triage
        case .untried: .untried
        case .works: started == nil && tries.isEmpty && (outcome ?? "").isEmpty ? .expired : .works
        case .ruledOut: never ? .never : tries.isEmpty ? .gone : .no
        }
    }

    /// The tries list, read. A line someone wrote by hand that does not parse stays in the file and is skipped here.
    var log: [Try] { tries.compactMap(Try.init) }

    /// How often it was really tried: dropping is not a try.
    var tryCount: Int {
        let n = log.filter { $0.result != .skip }.count
        // Finished in a library whose tries are not written down yet.
        return n == 0 && state == .works ? 1 : n
    }

    /// The no it holds now: when it was given, as well as anyone knows.
    var ruledOutOn: LooseDate? { state == .no || state == .never ? log.last { $0.date != nil && $0.result != .works }?.date : nil }

    /// A no being tried again right now.
    var isRetesting: Bool { status == .ruledOut && started.map { $0 > (doneAt ?? .distantPast) } ?? false }

    /// Started and without a verdict yet: a first try or a retest.
    var isUnderWay: Bool { isRetesting || (isOpen && started != nil) }

    /// Months a no rests after this many tries. Each no waits longer than the one before.
    static func rest(afterTries n: Int) -> Int {
        switch n {
        case 0: 3
        case 1: 6
        case 2: 12
        default: 24
        }
    }

    /// When a no may come back. nil: it is not a no, or nobody knows when it was given (then it is ready).
    var readyOn: Date? {
        guard state == .no, let d = ruledOutOn?.date else { return nil }
        return Calendar.current.date(byAdding: .month, value: Self.rest(afterTries: tryCount), to: d)
    }

    /// Rested long enough, or something saved since answers its reason. Never is never ready.
    func isReady(now: Date = Date()) -> Bool {
        guard state == .no else { return false }
        return !changed.isEmpty || (readyOn ?? .distantPast) <= now
    }

    /// The month a no given today would come back ("Still no · December 2028").
    func askAgain(now: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .month, value: Self.rest(afterTries: tryCount + 1), to: now) ?? now
    }

    /// A no written down as one line, not read by Claude yet.
    var isUnread: Bool { kind == .thing && status == .ruledOut && sorted == nil }

    /// Answered on that day with Works or No (a drop is not an answer).
    func isAnswered(on day: Date) -> Bool {
        guard let d = doneAt, Calendar.current.isDate(d, inSameDayAs: day) else { return false }
        return state == .works || (status == .ruledOut && log.last?.result == .no)
    }

    /// Whole months since the no.
    func age(now: Date = Date()) -> Int? {
        ruledOutOn.map { max(0, Calendar.current.dateComponents([.month], from: $0.date, to: now).month ?? 0) }
    }

    /// How long the no has stood, no more exact than its date: a year alone gives whole years.
    func standing(now: Date = Date()) -> String? {
        guard let d = ruledOutOn, let m = age(now: now) else { return nil }
        return Self.agePhrase(d.month == nil && m >= 12 ? m / 12 * 12 : m)
    }

    /// "2 years 10 months", "5 months", "this month".
    static func agePhrase(_ months: Int) -> String {
        if months < 1 { return "this month" }
        let y = months / 12, m = months % 12
        return [y > 0 ? "\(y) year\(y == 1 ? "" : "s")" : nil, m > 0 ? "\(m) month\(m == 1 ? "" : "s")" : nil]
            .compactMap { $0 }.joined(separator: " ")
    }

    /// Changes the latest try in place; every other line of the list stays as written.
    mutating func changeLastTry(_ change: (inout Try) -> Void) {
        guard let n = tries.lastIndex(where: { Try($0) != nil }), var t = Try(tries[n]) else { return }
        change(&t)
        tries[n] = t.raw
    }

    /// What it is, for a prompt: state, tries, reason, what is true today.
    var record: [(String, String)] {
        let said = state == .no || state == .never ? "reason" : "what came of it"
        return [("state", state == .no ? "ruled out" : state == .never ? "ruled out for good (never)" : state.rawValue),
                ("tries, date then result then words", tries.joined(separator: " | ")), (said, outcome ?? ""),
                (state == .no ? "what may have changed" : "", now)].filter { !$0.0.isEmpty && !$0.1.isEmpty }
    }

    /// Read, not tried: its verdicts say Worth it.
    var isReading: Bool { [.post, .article, .docs, .video].contains(kind) }
}

public extension Library {
    /// Records how a try ended, on the freshest copy. The words may follow: `say`.
    @discardableResult
    func record(_ item: Item, _ verdict: Verdict, words: String? = nil, tried already: Bool = false, now: Date = Date()) -> Item {
        guard var it = load(item.id) else { return item }
        let said = words.map { Fetcher.firstLine(ItemEdit.trim($0), max: 300) }.flatMap { $0.isEmpty ? nil : $0 }
        let was = it.state, tried = already || it.isUnderWay
        // Dropping what is a no already changes nothing but its reason.
        if verdict == .skip, was == .no || was == .never { return said.map { edit(it, ItemEdit(outcome: $0)) } ?? it }
        func log(_ r: Try.Result) { it.tries.append(Try(date: LooseDate(day: now), result: r, words: said ?? "").raw) }
        switch verdict {
        case .works:
            log(.works)
            it.status = .works
            it.never = false
            // The old reason is not what came of it.
            it.outcome = said
            if it.started == nil { it.started = now }
            it.doneAt = now
        case .no:
            log(.no)
            it.status = .ruledOut
            it.never = false
            // No new words: the reason it had still stands, unless it worked until now.
            it.outcome = said ?? (was == .no || was == .never ? it.outcome : nil)
            it.doneAt = now
        case .skip:
            // Something kept (Know, Reference) is only put away: it was never up for trying.
            let kept = it.kind != .thing && loadIntents().named(it.intent).map { !$0.canStart } ?? false
            if !kept || it.tryCount > 0 { log(.skip) }
            it.status = .ruledOut
            it.outcome = said
            it.doneAt = now
        case .never:
            if was != .no && was != .never || tried { log(tried ? .no : .skip); it.doneAt = now }
            it.status = .ruledOut
            it.never = true
            it.outcome = said ?? (was == .no || was == .never ? it.outcome : nil)
        }
        it.now = ""
        it.changed = []
        it.unsure = nil
        it.touched = now
        save(it, message: "\(verdict.rawValue.capitalized) \(it.id)")
        return it
    }

    /// What happened, written after the verdict: the outcome, and the words of the try it belongs to. `keepsTry`: the
    /// verdict added no try (Never on a no that stood), so the latest one keeps its own words.
    @discardableResult
    func say(_ item: Item, _ words: String, keepsTry: Bool = false) -> Item { edit(item, ItemEdit(outcome: words), keepsTry: keepsTry) }

    /// Something saved, or a page, answers a no's reason: it is ready, and Now says why. The last of `changed` is what Now
    /// rests on; a source with no line yet stands before it.
    @discardableResult
    func change(_ id: String, now line: String, by source: String) -> Item? {
        guard var it = load(id), it.state == .no, !line.isEmpty || !it.changed.contains(source) else { return nil }
        if line.isEmpty, !it.now.isEmpty { it.changed.insert(source, at: 0) } else {
            it.changed.removeAll { $0 == source }
            it.changed.append(source)
        }
        if !line.isEmpty { it.now = line }
        save(it, message: "Changed \(it.id)")
        return it
    }

    /// For a library from before tries were written down (or one an older Sift wrote to since): everything finished gets
    /// its one try, everything dropped from an Intent you start becomes a no with zero tries. One commit before and one
    /// after; nothing to do, no commit.
    func writeFirstTries() {
        let startable = Set(loadIntents().filter(\.canStart).map(\.id))
        let todo = loadAll().compactMap { i -> Item? in
            var it = i
            guard it.tries.isEmpty, let on = (it.doneAt ?? it.touched).map(LooseDate.init(day:)) else { return nil }
            switch it.state {
            case .works:
                it.tries = [Try(date: on, result: .works, words: it.outcome ?? "").raw]
                if it.started == nil { it.started = it.doneAt }
            // Dropped from Know or Reference: something kept, never tried.
            case .gone where startable.contains(it.intent ?? "") || it.started != nil:
                it.tries = [Try(date: on, result: .skip, words: it.outcome ?? "").raw]
            default: return nil
            }
            return it
        }
        guard !todo.isEmpty else { return }
        commitNowAs("Before tries are written down", allowEmpty: true)
        for it in todo { save(it, message: "First try of \(it.id)") }
        commitNowAs("Tries written down")
    }
}
