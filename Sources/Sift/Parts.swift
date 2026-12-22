import AppKit
import SiftCore
import SwiftUI

// The shapes every page is made of (retest CONTRACT §6): pills, discs, blocks of rows, and what shows a no.

/// A control. One commit pill per view; the others lie on the page (block), on a block (inset), or are only words.
struct Pill: View {
    enum Tone { case commit, block, inset, float, plain }
    let title: String
    var tone: Tone = .block
    var small = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @LocalState private var hovering = false

    init(_ title: String, _ tone: Tone = .block, small: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.tone = tone; self.small = small; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: small ? 14 : 15, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(!enabled ? Palette.ink3 : tone == .commit ? Palette.onCommit : tone == .plain ? Palette.ink2 : Palette.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, small || tone == .plain ? 14 : 22)
                .frame(height: small ? 32 : 44)
                .background { if tone != .plain || hovering { Capsule().fill(enabled ? fill : tone == .plain ? .clear : Palette.inset) } }
                .overlay { if hovering, enabled { Capsule().fill(tone == .commit ? Palette.onCommit.opacity(0.14) : Palette.ink.opacity(0.05)) } }
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        switch tone {
        case .commit: Palette.commit
        case .block: Palette.block
        case .inset: Palette.inset
        case .float: Palette.float
        case .plain: .clear
        }
    }
}

/// Shrinks a little while pressed.
struct PressScale: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// The face of a round tool: an outline symbol in a plain disc.
struct Disc: View {
    let symbol: String
    var size: CGFloat = 40
    @LocalState private var hovering = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .regular))
            .foregroundStyle(Palette.ink)
            .frame(width: size, height: size)
            .background(Palette.block, in: Circle())
            .overlay { if hovering { Circle().fill(Palette.ink.opacity(0.05)) } }
            .contentShape(Circle())
            .onHover { hovering = $0 }
    }
}

struct DiscButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 40
    let action: () -> Void

    init(_ symbol: String, _ label: String, size: CGFloat = 40, action: @escaping () -> Void) {
        self.symbol = symbol; self.label = label; self.size = size; self.action = action
    }

    var body: some View {
        Button(action: action) { Disc(symbol: symbol, size: size) }
            .buttonStyle(PressScale())
            .help(label)
            .accessibilityLabel(label)
    }
}

/// The title of a page and, quieter, how many there are.
struct PageTitle: View {
    let text: String
    var count: Int?
    var lines = 1

    var body: some View {
        HStack(spacing: 8) {
            Text(text).fontWeight(.medium).foregroundStyle(Palette.ink)
            if let count { Text("\(count)").foregroundStyle(Palette.ink3).monospacedDigit() }
        }
        .font(.system(size: 24))
        .tracking(-0.36)
        .lineLimit(lines)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A heading between blocks.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.ink).frame(height: 24).padding(.top, 6).padding(.bottom, -4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Rows on one block, parted by hairlines.
struct RowBlock<D: Identifiable, Row: View>: View {
    let data: [D]
    @ViewBuilder var row: (D) -> Row

    init(_ data: [D], @ViewBuilder row: @escaping (D) -> Row) { self.data = data; self.row = row }

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.element.id) { n, d in
                VStack(spacing: 0) {
                    if n > 0 { Hairline() }
                    row(d)
                }
                .id(d.id)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// A page's content: 24 from the sides, blocks 14 apart, room at the foot for the composer that floats there.
struct PageScroll<C: View>: View {
    var foot: CGFloat = 100
    @ViewBuilder var content: C

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, foot)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.ground)
    }
}

/// An Item's mark: its Intent's icon in ink, or the no's.
struct ItemMark: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var size: CGFloat = 17

    var body: some View {
        let icon = model.intent(item.intent)?.icon ?? (item.status == .ruledOut ? "circle.slash" : item.kind.symbol)
        IntentGlyph(icon: icon, size: size).foregroundStyle(Palette.ink).frame(width: size + 4).accessibilityHidden(true)
    }
}

extension Kind {
    /// For an Item without an Intent.
    var symbol: String {
        switch self {
        case .problem: "exclamationmark.circle"
        case .idea: "lightbulb"
        case .thing: "circle.slash"
        default: "link"
        }
    }
}

/// One Item to try: what to do, whose step it is, minutes, Start. The row opens the Item.
struct TryRow: View {
    @Environment(AppModel.self) private var model
    let item: Item
    /// Untried names the Item beside its step; This month shows the step alone.
    var named = false
    /// Chosen with the arrow keys.
    var on = false
    var open: () -> Void
    var start: () -> Void
    @LocalState private var hovering = false

    var body: some View {
        let canStart = model.intent(item.intent)?.canStart == true
        let stepped = canStart && !item.step.isEmpty
        HStack(spacing: 14) {
            ItemMark(item: item)
            let title = Text(stepped ? item.step : item.title).font(.system(size: 15)).foregroundStyle(Palette.ink).lineLimit(1)
            if named {
                // The second name gives way: cut short while there is room for some of it, then gone.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        title.fixedSize()
                        Text(stepped ? item.title : item.status == .new ? "Sorting" : item.origin)
                            .font(.system(size: 14)).foregroundStyle(Palette.ink3).lineLimit(1)
                            .frame(minWidth: 90, idealWidth: 90, maxWidth: .infinity, alignment: .leading)
                    }
                    title.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else { title }
            Spacer(minLength: 0)
            if canStart {
                if let m = item.minutes { Text(Self.minutes(m)).font(.system(size: 14)).foregroundStyle(Palette.ink3).monospacedDigit().fixedSize() }
                Pill(item.started == nil ? "Start" : "Continue", .inset, small: true, action: start)
            }
        }
        .frame(height: 52)
        .rowLight(on: on, hovering: hovering)
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        // Pressing the row opens it. Without this, the combined row takes over its button's action and starts Claude.
        .accessibilityAction(.default, open)
        .accessibilityAction(named: canStart ? "Start" : "Open", canStart ? start : open)
    }

    /// "15 min", "1 hr", "2 hr".
    static func minutes(_ m: Int) -> String { m >= 60 ? "\(m / 60) hr" : "\(m) min" }
}

extension View {
    /// The light under a row that is pointed at or chosen; it reaches a little past the text.
    func rowLight(on: Bool, hovering: Bool) -> some View {
        background {
            if on || hovering {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.ink.opacity(on ? 0.07 : 0.03)).padding(.horizontal, -14)
                    .padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
    }
}

/// An Item that has its answer: the user's words, editable in place, and the answer.
struct AnswerRow: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var open: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: item.state == .works ? "checkmark.circle" : "circle.slash").font(.system(size: 17)).foregroundStyle(Palette.ink).frame(width: 21)
                .accessibilityHidden(true)
            Button(action: open) {
                Text(item.title).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink).lineLimit(1)
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            WordsField(item: item, autofocus: model.askingWords == item.id)
            Text(item.answer).font(.system(size: 14)).foregroundStyle(Palette.ink3).fixedSize()
        }
        .frame(height: 60)
        .accessibilityElement(children: .contain)
    }
}

/// What the user says of a try, in serif, editable in place; ↩ saves, empty is fine.
struct WordsField: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var prompt = "What happened?"
    var size: CGFloat = 16
    var color = Palette.ink2
    var lines = 1
    var autofocus = false
    var onCommit: () -> Void = {}
    @LocalState private var text = ""
    @LocalState private var typed = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Palette.ink3), axis: lines > 1 ? .vertical : .horizontal)
            .textFieldStyle(.plain)
            .font(.serif(size))
            .foregroundStyle(color)
            .lineLimit(1...max(1, lines))
            .focused($focused)
            .onSubmit { commit(); model.keysBack += 1 }
            .onChange(of: focused) { if !focused { commit() } }
            .onChange(of: text) {
                guard focused else { return }
                if autofocus { model.words = text } else { typed = true; model.typing = (item, text) }
            }
            // Gone with its page before ↩: what was typed stays.
            .onDisappear { if typed { commit() } }
            .onAppear {
                // Right after a verdict it starts empty: an older reason stands until something is typed.
                text = autofocus ? "" : item.outcome ?? ""
                if autofocus { DispatchQueue.main.async { focused = true } }
            }
            .onChange(of: autofocus) {
                if autofocus { DispatchQueue.main.async { focused = true } }
                // Left without words: the reason that stands is shown again.
                else if text.trimmingCharacters(in: .whitespaces).isEmpty { text = item.outcome ?? "" }
            }
            .onChange(of: item.outcome) { if !focused { text = item.outcome ?? "" } }
            .environment(\.layoutDirection, text.startsRightToLeft ? .rightToLeft : .leftToRight)
            .accessibilityLabel(prompt)
    }

    private func commit() {
        // Only what was typed is saved: a click in and out changes nothing.
        let changed = typed
        typed = false
        if !autofocus {
            if changed { model.typing = nil; model.setWords(item, text) }
        } else if model.askingWords == item.id {
            model.words = text
            model.finishWords()
            if text.trimmingCharacters(in: .whitespaces).isEmpty { text = item.outcome ?? "" }
        }
        focused = false
        onCommit()
    }
}

/// When a no was given, for one whose date nobody wrote down: a word that turns into a field.
struct WhenField: View {
    @Environment(AppModel.self) private var model
    let item: Item
    @LocalState private var editing = false
    @LocalState private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        if editing {
            TextField("", text: $text, prompt: Text("March 2023").foregroundStyle(Palette.ink3))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink)
                .focused($focused)
                .frame(width: 110)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Palette.inset, in: Capsule())
                .onSubmit { commit(leaving: false); if !editing { model.keysBack += 1 } }
                .onExitCommand { editing = false; model.keysBack += 1 }
                .onChange(of: focused) { if !focused { commit(leaving: true) } }
                .onAppear { DispatchQueue.main.async { focused = true } }
                .onDisappear { if editing { commit(leaving: true) } }
                .accessibilityLabel("When was “\(item.title)” ruled out?")
        } else {
            Button("When?") { text = ""; editing = true }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink)
                .underline()
                .accessibilityLabel("When was “\(item.title)” ruled out?")
        }
    }

    /// A date it cannot read stays in the field to be changed; leaving the field gives up.
    private func commit(leaving: Bool) {
        if let d = LooseDate(typed: text) { model.edit(item, ItemEdit(when: d.raw)); editing = false } else if leaving || text.isEmpty { editing = false }
    }
}

// MARK: A no, cooling

/// How warm a no still is, in real time: ember on its day, half at 13 months, ash from 30 (CONTRACT §6).
enum Heat {
    static func color(_ months: Double) -> Color {
        let cold = months <= 0 ? 0 : months <= 13 ? months / 26 : months < 30 ? 0.5 + (months - 13) / 34 : 1
        return Palette.ember.mix(with: Palette.ash, by: cold, in: .perceptual)
    }

    /// The colours of a bar that runs from the no to today.
    static func gradient(_ months: Double) -> LinearGradient {
        // Enough stops that the straight blend between two of them does not go muddy.
        let end = min(months, 30)
        var stops = (0...8).map { n in Gradient.Stop(color: color(end * Double(n) / 8), location: months > 0 ? end / months * Double(n) / 8 : Double(n) / 8) }
        stops.append(.init(color: color(months), location: 1))
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }
}

/// Diagonal stripes: a Never, which does not cool.
struct Hatch: View {
    var body: some View {
        Canvas { g, size in
            var p = Path()
            var x = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 8 * 2.squareRoot()
            }
            g.stroke(p, with: .color(Palette.ash), lineWidth: 3)
        }
        .clipShape(Capsule())
    }
}

/// The bar of one no: warm at its day, cold today; striped when it is never tried again.
struct CoolBar: View {
    let item: Item
    var height: CGFloat = 10

    var body: some View {
        Group {
            if item.state == .never { Hatch() } else { Capsule().fill(Heat.gradient(item.monthsCold)) }
        }
        .frame(height: height)
    }
}

/// The bar over a no with its dates: `rings` adds a ring for each earlier try, on the same time axis (its own page).
struct CoolStrip: View {
    let item: Item
    var rings = false

    var body: some View {
        if let on = item.ruledOutOn {
            let earlier = rings ? item.earlierTries : []
            let from = earlier.first?.date ?? on.date, span = max(1, Date().timeIntervalSince(from))
            let at: (LooseDate) -> Double = { min(1, max(0, $0.date.timeIntervalSince(from) / span)) }
            // The rings stand 3 over the bar.
            let top: CGFloat = rings ? 3 : 0
            GeometryReader { g in
                let w = g.size.width, start = at(on) * w
                ZStack(alignment: .topLeading) {
                    CoolBar(item: item).frame(width: max(10, w - start)).offset(x: min(start, w - 10), y: top)
                    ForEach(Array(earlier.enumerated()), id: \.offset) { _, d in
                        Circle().fill(Palette.ground).overlay(Circle().strokeBorder(Palette.quiet, lineWidth: 2.5))
                            .frame(width: 16, height: 16)
                            .offset(x: min(at(d) * w, max(0, start - 18)))
                    }
                    // A date is written only where it does not run into the next one.
                    ForEach(Array(labelled(earlier, at: at, width: w, end: start).enumerated()), id: \.offset) { _, d in
                        label(d.title).offset(x: at(d) * w, y: top + 18)
                    }
                    // A no from this month has no length yet: its date alone, at today's end.
                    let fresh = item.state != .never && item.age() == 0
                    if !fresh { label(rings && item.tryCount > 0 ? on.title : "\(on.title) · \(item.tryName)").offset(x: min(start, max(0, w - 300)), y: top + 18) }
                    label(item.state == .never ? "Never" : fresh ? on.title : item.standing() ?? "").frame(maxWidth: .infinity, alignment: .trailing).offset(y: top + 18)
                }
            }
            .frame(height: top + 36)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Ruled out in \(on.title), \(item.tryName), \(item.state == .never ? "never again" : item.age() == 0 ? "this month" : (item.standing() ?? "") + " ago")")
        } else {
            HStack(spacing: 4) {
                WhenField(item: item)
                label("· \(item.tryName)")
            }
        }
    }

    private func label(_ s: String) -> some View { Text(s).font(.system(size: 13)).foregroundStyle(Palette.ink3).lineLimit(1).fixedSize() }

    private func labelled(_ dates: [LooseDate], at: (LooseDate) -> Double, width: CGFloat, end: CGFloat) -> [LooseDate] {
        var out: [LooseDate] = [], next = end
        for d in dates.reversed() where at(d) * width + 120 <= next { out.append(d); next = at(d) * width }
        return out
    }
}

extension Item {
    /// Months from the no to today, as the bar draws them.
    var monthsCold: Double { ruledOutOn.map { max(0, Date().timeIntervalSince($0.date) / (30.44 * 86400)) } ?? 30 }

    /// Dated tries before the no it holds now, oldest first.
    var earlierTries: [LooseDate] {
        guard let on = ruledOutOn, let last = log.lastIndex(where: { $0.date == on && $0.result != .works }) else { return [] }
        return log[..<last].compactMap(\.date)
    }

    /// "not tried", "first try", "second try", "4th try": which try the no comes from.
    var tryName: String {
        switch tryCount {
        case 0: "not tried"
        case 1: "first try"
        case 2: "second try"
        case 3: "third try"
        case let n: (NumberFormatter.localizedString(from: NSNumber(value: n), number: .ordinal)) + " try"
        }
    }

    /// "3 tries", "1 try", "not tried".
    var tryTotal: String { tryCount == 0 ? "not tried" : tryCount == 1 ? "1 try" : "\(tryCount) tries" }

    /// The answer in a word or two: "Works now" after a no, "Works", "No · June 2027", "Never".
    var answer: String {
        switch state {
        case .works: log.dropLast().contains { $0.result != .works } ? "Works now" : "Works"
        case .no: readyOn.map { "No · \($0.monthAndYear)" } ?? "No"
        case .never: "Never"
        case .gone: "Dropped"
        default: ""
        }
    }

    /// Where it came from: "Post by @someone", "Repo on GitHub", "thinkui.xyz", "Your idea".
    var origin: String {
        switch source {
        case .you: "Your \(kind.title.lowercased())"
        case .x: author.map { "\(kind.title) by \($0)" } ?? "\(kind.title) on X"
        case .github: "\(kind.title) on GitHub"
        case .web: displayURL ?? kind.title
        }
    }
}

extension Date {
    var monthAndYear: String { formatted(.dateTime.month(.wide).year()) }
    /// "18 December", with the year when it is another one.
    var longDay: String {
        Calendar.current.isDate(self, equalTo: Date(), toGranularity: .year) ? formatted(.dateTime.day().month(.wide)) : formatted(.dateTime.day().month(.wide).year())
    }
    /// "18 Dec", with the year when it is another one.
    var shortDay: String {
        Calendar.current.isDate(self, equalTo: Date(), toGranularity: .year) ? formatted(.dateTime.day().month(.abbreviated))
            : formatted(.dateTime.day().month(.abbreviated).year())
    }
}

/// What the user said then, and what is true today, side by side: the whole case for a retest.
struct ThenNow: View {
    @Environment(AppModel.self) private var model
    let item: Item
    /// On its own page the conversation needs the room.
    var mini = false

    var body: some View {
        HStack(spacing: 4) {
            pane("Then", color: Palette.then, left: true, right: !hasNow) {
                if let said = item.lastNo?.words ?? item.reason { quote(said, ink: Palette.ink2) } else {
                    WordsField(item: item, prompt: "Why not?", size: mini ? 24 : 34, lines: 4).padding(.top, mini ? 6 : 10)
                }
            }
            if item.state == .works {
                // The retest's own answer took the place of what others say.
                pane("Works since \((item.doneAt ?? item.created).longDay)", color: Palette.now, left: false, right: true) {
                    if model.askingWords != item.id {
                        WordsField(item: item, prompt: "What came of it?", size: mini ? 24 : 34, color: Palette.ink, lines: 4).padding(.top, mini ? 6 : 10)
                    }
                }
            } else if hasNow {
                pane("Now", color: Palette.now, left: false, right: true) {
                    quote(nowLine, ink: Palette.ink)
                    // On This month the source stands at the foot of the pane.
                    if !mini { Spacer(minLength: 0).layoutPriority(1) }
                    sources
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func pane<C: View>(_ name: String, color: Color, left: Bool, right: Bool, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.system(size: 13)).foregroundStyle(Palette.ink3)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, mini ? 24 : 28)
        .padding(.top, mini ? 18 : 26)
        .padding(.bottom, mini ? 20 : 26)
        .frame(maxWidth: .infinity, minHeight: mini ? 0 : 246, maxHeight: .infinity, alignment: .topLeading)
        .background(color, in: UnevenRoundedRectangle(topLeadingRadius: left ? 24 : 12, bottomLeadingRadius: left ? 24 : 12,
                                                      bottomTrailingRadius: right ? 24 : 12, topTrailingRadius: right ? 24 : 12, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func quote(_ s: String, ink: Color) -> some View {
        // Long words get smaller letters, so a pane stays a glance.
        let size: CGFloat = mini ? (s.count > 110 ? 18 : 24) : s.count > 190 ? 20 : s.count > 95 ? 26 : 34
        return Text(s)
            .font(.serif(size)).tracking(-0.015 * size).lineSpacing(size * 0.02)
            .foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
            .direction(of: s)
            .textSelection(.enabled)
            .padding(.top, mini ? 6 : 10)
    }

    private var hasNow: Bool { item.state == .works || (item.state != .never && !nowLine.isEmpty) }

    /// What changed, or, for a no that is ready when nothing is known to have, what time and one retest cost.
    private var nowLine: String {
        if !item.now.isEmpty { return item.now }
        guard item.isReady() || item.isRetesting else { return "" }
        let age = item.age().flatMap { $0 > 0 ? "\(item.standing() ?? "") later." : nil }
        let cost = item.minutes.map { "One retest costs \($0 >= 60 ? "\($0 / 60) hour\($0 >= 120 ? "s" : "")" : "\($0) minutes")." }
        return [age, cost].compactMap { $0 }.joined(separator: " ")
    }

    /// What the change rests on: the latest, or on its own page the last three.
    @ViewBuilder
    private var sources: some View {
        ForEach(Array(item.changed.reversed().prefix(mini ? 3 : 1).enumerated()), id: \.element) { n, c in
            Button { model.openSource(c) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "link").font(.system(size: 14))
                    Text(model.sourceName(c)).lineLimit(1).truncationMode(.middle)
                }
                .font(.system(size: 14))
                .foregroundStyle(Palette.ink2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, n > 0 ? 8 : mini ? 12 : 18)
            .accessibilityLabel("Source: \(model.sourceName(c))")
        }
        if item.changed.isEmpty, model.lookingUp == item.id {
            ProgressView().controlSize(.small).padding(.top, 18).accessibilityLabel("Looking for what changed")
        }
    }
}

extension Item {
    /// The no it had before it worked, with its reason.
    var lastNo: Try? { state == .works ? log.last { $0.result != .works && !$0.words.isEmpty } : nil }

    /// The words of its no. Before Claude has read a line written down, the line itself.
    var reason: String? {
        if let o = outcome, !o.isEmpty { return o }
        return isUnread && !body.isEmpty ? body : nil
    }
}

extension AppModel {
    /// What a no's change rests on: an Item here, or a page.
    func sourceName(_ s: String) -> String {
        if let i = item(s) { return i.title }
        return URL(string: s)?.host()?.replacingOccurrences(of: "www.", with: "") ?? s
    }

    func openSource(_ s: String) {
        if item(s) != nil { reveal(s) } else if let u = URL(string: s), ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
    }
}
