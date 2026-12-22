import Foundation

/// The month's one retest (ADR 0008), chosen on this Mac with no tokens, kept in .sift/month.json like today.json:
/// a view, not the user's data. What the user decides is in the Item's own file.
public struct Month: Codable, Sendable, Equatable {
    /// yyyy-MM.
    public var month: String = ""
    public var pick: String?
    /// When it was picked: a verdict later than this is the month's answer.
    public var picked: Date?
    /// Passed on with "Another one".
    public var passed: [String] = []
    /// Noes Claude already looked up on the web this month: once each.
    public var looked: [String] = []
    /// "Later" on the first day.
    public var later: Bool = false

    public init() {}

    static func name(_ d: Date) -> String { String(Library.dayFormatter.string(from: d).prefix(7)) }

    /// Ready noes, best first: something changed, cheap, tried least, oldest.
    public static func ready(_ items: [Item], now: Date = Date()) -> [Item] {
        func key(_ i: Item) -> (Int, Int, Int, Date) {
            (i.changed.isEmpty ? 1 : 0, (i.minutes ?? 60) <= 30 ? 0 : 1, i.tryCount, i.ruledOutOn?.date ?? .distantPast)
        }
        return items.filter { $0.isReady(now: now) }.sorted { a, b in
            let x = key(a), y = key(b)
            return x == y ? a.id < b.id : x < y
        }
    }

    /// The no that is ready soonest, when none is now. One that is ready already was passed on this month.
    public static func next(_ items: [Item], now: Date = Date()) -> Item? {
        items.filter { !$0.isReady(now: now) && $0.readyOn != nil }.min { $0.readyOn! < $1.readyOn! }
    }

    /// The month's retest got its verdict.
    public func isAnswered(by i: Item) -> Bool {
        guard i.id == pick, let picked, let done = i.doneAt, !i.isRetesting else { return false }
        return done > picked && (i.state == .works || i.state == .no || i.state == .never)
    }

    /// Brings the month up to date: a new month starts fresh, but a retest under way stays; a pick that is no longer
    /// ready, or was made a Never, gives way; an answered one stays until the month ends.
    public func refreshed(items: [Item], now: Date = Date()) -> Month {
        var m = self
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if m.month != Self.name(now) {
            let going = m.pick.flatMap { byID[$0] }.map(\.isRetesting) ?? false
            let kept = going ? (m.pick, m.picked) : (nil, nil)
            m = Month()
            m.month = Self.name(now)
            (m.pick, m.picked) = kept
        }
        if let p = m.pick {
            let i = byID[p]
            let stays = i.map { m.isAnswered(by: $0) || $0.isRetesting || ($0.isReady(now: now) && !m.passed.contains(p)) } ?? false
            if !stays { m.pick = nil; m.picked = nil }
        }
        if m.pick == nil, let i = Self.ready(items, now: now).first(where: { !m.passed.contains($0.id) }) {
            m.pick = i.id
            m.picked = now
        }
        return m
    }

    /// "Another one" has somewhere to go.
    public func hasOther(_ items: [Item], now: Date = Date()) -> Bool {
        Self.ready(items, now: now).contains { $0.id != pick && !passed.contains($0.id) }
    }

    public mutating func another() {
        if let p = pick { passed.append(p) }
        pick = nil
        picked = nil
    }

    /// A retest started from Ruled out is the month's.
    public mutating func choose(_ id: String, now: Date = Date()) {
        guard pick != id else { return }
        pick = id
        picked = now
        passed.removeAll { $0 == id }
    }

    // MARK: File

    public static func url(in lib: Library) -> URL { lib.stateDir.appending(path: "month.json") }

    public static func load(in lib: Library) -> Month {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let d = try? Data(contentsOf: url(in: lib)), let m = try? dec.decode(Month.self, from: d) else { return Month() }
        return m
    }

    public func save(in lib: Library) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: lib.stateDir, withIntermediateDirectories: true)
        if let d = try? enc.encode(self) { try? d.write(to: Self.url(in: lib), options: .atomic) }
    }
}
