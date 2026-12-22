import SiftCore
import SwiftUI

/// Home (mockups "Then and now" and "This month, once the retest is done"): the month's one retest with what the user said
/// then and what is true today, and the day's first tries under it. Answered, or with none ready, the first try is the
/// loud one. Before anything is ruled out: the first day.
struct MonthPage: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        if model.showsFirstDay { FirstDay() } else {
            PageScroll {
                if let no = model.retest, !model.month.isAnswered(by: no) { retest(no) } else if model.loaded { rest }
            }
            // The page itself takes the first focus, so no button starts out with a ring; Tab goes on from here.
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { if model.askingWords == nil { focused = true } }
            .keysComeBack($focused)
            .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask, or find something you saved", origin: "This month") }
            .contextMenu {
                let c = ChatHub.shared.conversation(for: .today)
                if !c.isEmpty { Button("Clear Conversation") { c.clear() } }
            }
        }
    }

    // MARK: With a retest

    @ViewBuilder
    private func retest(_ no: Item) -> some View {
        let list = model.items(for: .month)
        Button { model.show(no, in: list) } label: {
            PageTitle(text: no.title).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens its page")
        // One of its own per no: words typed for one never land on the next.
        CoolStrip(item: no).id("strip \(no.id)")
        ThenNow(item: no).id("case \(no.id)")
        HStack(spacing: 8) {
            Pill(no.isRetesting ? "Continue" : again(no), .commit) { model.startItem(no, in: list) }
                .keyboardShortcut(.return, modifiers: .command)
            if !no.isRetesting, model.month.hasOther(model.items) { Pill("Another one") { model.anotherRetest() } }
            Spacer(minLength: 0)
            Pill("Never", .plain) { model.give(no, .never) }
        }
        let open = openPicks
        if !model.picks.isEmpty {
            SectionTitle("First tries")
            rows(open, list: list)
        }
    }

    // MARK: Without one

    @ViewBuilder
    private var rest: some View {
        let list = model.items(for: .month), open = openPicks
        PageTitle(text: Date().formatted(.dateTime.month(.wide))).frame(height: 40)
        if let done = model.retest {
            answers([done], list: list)
        } else if let next = Month.next(model.items), let on = next.readyOn {
            waiting(next, on, list: list)
        }
        if let first = open.first {
            TryCard(item: first, open: { model.show(first, in: list) }, start: { model.startItem(first, in: list) })
        }
        rows(Array(open.dropFirst()), list: list)
        if model.retest == nil, open.isEmpty, model.picks.isEmpty, model.noes.isEmpty {
            Text("Nothing to try").font(.serif(19)).foregroundStyle(Palette.ink3)
        }
    }

    /// No no is ready: the one that comes back soonest, with its month.
    private func waiting(_ no: Item, _ on: Date, list: [Item]) -> some View {
        Button { model.show(no, in: list) } label: {
            HStack(spacing: 14) {
                ItemMark(item: no)
                Text(no.title).fontWeight(.medium).foregroundStyle(Palette.ink).lineLimit(1).layoutPriority(1)
                Text(no.reason ?? "").font(.serif(16)).foregroundStyle(Palette.ink3).lineLimit(1)
                Spacer(minLength: 0)
                Text(on.monthAndYear).font(.system(size: 14)).foregroundStyle(Palette.ink3).fixedSize()
            }
            .font(.system(size: 15))
            .frame(height: 60)
            .padding(.horizontal, 24)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(no.title), again in \(on.monthAndYear)")
    }

    // MARK: Rows

    private var openPicks: [Item] { model.picks.filter { !model.isFinishedToday($0) } }

    /// The open first tries, then today's answered ones with their words.
    @ViewBuilder
    private func rows(_ open: [Item], list: [Item]) -> some View {
        if !open.isEmpty {
            RowBlock(open) { i in
                TryRow(item: i, open: { model.show(i, in: list) }, start: { model.startItem(i, in: list) })
                    .contextMenu {
                        Button("Not Today") { model.notToday(i) }
                        Button("Drop") { model.drop(i) }
                    }
            }
        }
        let answered = model.picks.filter { model.isFinishedToday($0) && $0.id != model.month.pick }
        if !answered.isEmpty { answers(answered, list: list) }
    }

    private func answers(_ items: [Item], list: [Item]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { n, i in
                if n > 0 { Hairline() }
                AnswerRow(item: i) { model.show(i, in: list) }
            }
        }
        .padding(.horizontal, 24)
        .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func again(_ no: Item) -> String { no.minutes.map { "Try again · \(TryRow.minutes($0))" } ?? "Try again" }
}

/// The first try that leads the page when there is no retest: its step, why today, Start.
struct TryCard: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var open: () -> Void
    var start: () -> Void

    var body: some View {
        let stepped = !item.step.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) {
                HStack(spacing: 8) {
                    ItemMark(item: item, size: 15)
                    Text(model.intents.title(item.intent) + (stepped ? " · \(item.title)" : "")).lineLimit(1)
                }
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Text(stepped ? item.step : item.title)
                .font(.system(size: 40)).tracking(-1.2)
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .direction(of: stepped ? item.step : item.title)
                .frame(maxWidth: 700, alignment: .leading)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            let line = model.today.lines[item.id] ?? (item.why.isEmpty ? item.summary : item.why)
            if !line.isEmpty {
                Text(line)
                    .font(.serif(19)).lineSpacing(5)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .direction(of: line)
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(.top, 12)
            }
            HStack(spacing: 8) {
                Pill((item.started == nil ? "Start" : "Continue") + (item.started == nil ? item.minutes.map { " · \(TryRow.minutes($0))" } ?? "" : ""), .commit, action: start)
                    .keyboardShortcut(.return, modifiers: .command)
                Pill("Not today", .inset) { model.notToday(item) }
            }
            .padding(.top, 26)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// The first day (mockup "The first day"): ten noes, one line each, as they come to mind. Each is saved on ↩ and read by
/// Claude in the background. Ruled out shows the same page while it is empty.
struct FirstDay: View {
    @Environment(AppModel.self) private var model
    @LocalState private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        // In the order they were written.
        let noes = model.noes.sorted { $0.created < $1.created }
        ScrollViewReader { proxy in
            PageScroll(foot: 24) {
                Text("What have you ruled out?")
                    .font(.system(size: 48)).tracking(-1.44)
                    .foregroundStyle(Palette.ink)
                    .padding(.top, -2).padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(noes.enumerated()), id: \.element.id) { n, i in
                        line(n + 1, i)
                        Hairline()
                    }
                    HStack(spacing: 14) {
                        number(noes.count + 1)
                        TextField("", text: $text, prompt: Text("A tool, a channel, a skill, a way of working").foregroundStyle(Palette.ink3))
                            .textFieldStyle(.plain)
                            .font(.system(size: 15))
                            .foregroundStyle(Palette.ink)
                            .focused($focused)
                            .onSubmit(add)
                            .environment(\.layoutDirection, text.startsRightToLeft ? .rightToLeft : .leftToRight)
                            .accessibilityLabel("What have you ruled out?")
                    }
                    .frame(height: 64)
                    .id("input")
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                HStack(spacing: 4) {
                    ForEach(0..<10, id: \.self) { n in Capsule().fill(n < noes.count ? Palette.ink : Palette.inset).frame(height: 10) }
                }
                .padding(.top, 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(min(10, noes.count)) of 10")
                HStack(spacing: 8) {
                    Pill("Pick my first retest", .commit) { add(); model.leaveFirstDay(later: false) }
                        .disabled(noes.isEmpty && !typed)
                        .keyboardShortcut(.return, modifiers: .command)
                    if model.section == .month { Pill("Later", .plain) { add(); model.leaveFirstDay(later: true) } }
                }
                .padding(.top, 8)
            }
            .contentMargins(.horizontal, 96, for: .scrollContent)
            .contentMargins(.top, 36, for: .scrollContent)
            .onChange(of: noes.count) { proxy.scrollTo("input", anchor: .center) }
        }
        .onAppear {
            model.writingNoes = true
            DispatchQueue.main.async { focused = true }
        }
    }

    private var typed: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func number(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 15)).foregroundStyle(Palette.ink3).monospacedDigit().frame(width: 22, alignment: .leading).accessibilityHidden(true)
    }

    private func line(_ n: Int, _ i: Item) -> some View {
        let words = i.body.isEmpty ? i.title : i.body
        return HStack(spacing: 14) {
            number(n)
            Text(words).font(.system(size: 15)).foregroundStyle(Palette.ink).lineLimit(1).direction(of: words).help(words)
            if !i.isUnread {
                HStack(spacing: 4) {
                    Text(i.tryTotal + (i.ruledOutOn.map { " · \($0.title)" } ?? " ·"))
                    if i.ruledOutOn == nil { WhenField(item: i) }
                }
                .font(.system(size: 14)).foregroundStyle(Palette.ink3).fixedSize()
            }
        }
        .frame(height: 56)
        .contentShape(Rectangle())
        .contextMenu { Button("Delete") { model.delete(i) } }
        .accessibilityElement(children: .contain)
    }

    private func add() {
        guard typed else { return }
        let new = Capture.no(text)
        text = ""
        if model.item(new.id) == nil { model.items.insert(new, at: 0) }
        focused = true
    }
}
