import SiftCore
import SwiftUI

/// Ruled out (mockup "Ruled out"): every no on one time axis, from the day it was given to today, cooling as it goes. Rings
/// are earlier tries; the month's retest stands out and holds the one button.
struct OutPage: View {
    @Environment(AppModel.self) private var model
    @LocalState private var cursor = ListCursor()
    @FocusState private var focused: Bool

    var body: some View {
        let noes = model.noes
        if model.loaded, noes.isEmpty || model.writingNoes { FirstDay() } else {
            let axis = TimeAxis(noes)
            VStack(alignment: .leading, spacing: 14) {
                PageTitle(text: "Ruled out", count: noes.count).frame(height: 40)
                VStack(spacing: 0) {
                    head(axis)
                    ScrollViewReader { proxy in
                        // Few noes: the block ends with them. Many: they scroll and the axis stays.
                        ViewThatFits(in: .vertical) {
                            lanes(noes, axis)
                            // The light under a row reaches past the text; the scroll view must not cut it.
                            ScrollView { lanes(noes, axis).padding(.bottom, 8).padding(.horizontal, 14) }.scrollIndicators(.automatic).padding(.horizontal, -14)
                        }
                        .listKeys(noes, cursor, focused: $focused, proxy: proxy)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 14)
                .background(Palette.block, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 100)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.ground)
            .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask about these", origin: "Ruled out") }
        }
    }

    private static let name: CGFloat = 236, end: CGFloat = 150

    private func head(_ axis: TimeAxis) -> some View {
        HStack(spacing: 16) {
            Color.clear.frame(width: Self.name)
            GeometryReader { g in
                ForEach(axis.marks, id: \.at) { m in Text(m.title).fixedSize().offset(x: m.at * g.size.width) }
            }
            Text("since then").frame(width: Self.end, alignment: .trailing).frame(maxHeight: .infinity, alignment: .top)
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.ink3)
        .frame(height: 18)
        .accessibilityHidden(true)
    }

    private func lanes(_ noes: [Item], _ axis: TimeAxis) -> some View {
        VStack(spacing: 0) {
            ForEach(noes) { i in
                let months = model.month.pick == i.id && !model.month.isAnswered(by: i)
                Lane(item: i, axis: axis, isMonths: months, on: cursor.id == i.id, nameWidth: Self.name, endWidth: Self.end,
                     open: { model.show(i, in: noes) }, again: { model.startItem(i, in: noes) })
                    .contextMenu { ItemMenu(item: i) }
                    .id(i.id)
            }
        }
    }
}

/// From the first of January of the oldest no's year to today.
struct TimeAxis {
    let start: Date
    let now: Date
    let marks: [(title: String, at: Double)]

    init(_ noes: [Item], now: Date = Date()) {
        let cal = Calendar(identifier: .gregorian)
        let oldest = noes.flatMap { $0.log.compactMap(\.date?.date) }.min() ?? now
        let from = cal.component(.year, from: oldest), to = cal.component(.year, from: now)
        let start = cal.date(from: DateComponents(year: from, month: 1, day: 1)) ?? oldest
        self.start = start
        self.now = now
        let span = max(1, now.timeIntervalSince(start))
        func at(_ d: Date) -> Double { d.timeIntervalSince(start) / span }
        if from == to {
            // Everything within this year: quarters instead of years.
            marks = stride(from: 1, to: cal.component(.month, from: now) + 1, by: 3).compactMap { m in
                cal.date(from: DateComponents(year: from, month: m, day: 1)).map { ($0.formatted(.dateTime.month(.wide)), at($0)) }
            }.filter { $0.1 < 0.93 }
        } else {
            let every = max(1, Int((Double(to - from + 1) / 8).rounded(.up)))
            marks = stride(from: from, through: to, by: every).compactMap { y in
                cal.date(from: DateComponents(year: y, month: 1, day: 1)).map { ("\(y)", at($0)) }
            }.filter { $0.1 < 0.97 }
        }
    }

    func at(_ d: Date) -> Double { min(1, max(0, d.timeIntervalSince(start) / max(1, now.timeIntervalSince(start)))) }
}

/// One no on the axis. The whole lane opens it.
struct Lane: View {
    let item: Item
    let axis: TimeAxis
    let isMonths: Bool
    let on: Bool
    let nameWidth: CGFloat
    let endWidth: CGFloat
    var open: () -> Void
    var again: () -> Void
    @LocalState private var hovering = false

    var body: some View {
        HStack(spacing: 16) {
            Text(item.title).fontWeight(isMonths ? .medium : .regular).foregroundStyle(Palette.ink).lineLimit(1)
                .frame(width: nameWidth, alignment: .leading)
            track
            end.frame(width: endWidth, alignment: .trailing)
        }
        .font(.system(size: 15))
        .frame(height: isMonths ? 48 : 35)
        .background {
            if isMonths || hovering || on {
                RoundedRectangle(cornerRadius: isMonths ? 18 : 14, style: .continuous)
                    .fill(isMonths ? AnyShapeStyle(Palette.inset) : AnyShapeStyle(Palette.ink.opacity(on ? 0.07 : 0.03)))
                    .overlay { if isMonths, on { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.ink.opacity(0.05)) } }
                    .padding(.horizontal, -14)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        // Without a date the lane holds a field of its own, "When?".
        .accessibilityElement(children: item.ruledOutOn == nil ? .contain : .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(spoken)
        .accessibilityAction(.default, open)
        .accessibilityActions { if isMonths { Button(item.isRetesting ? "Continue" : "Try again", action: again) } }
    }

    @ViewBuilder
    private var track: some View {
        if let on = item.ruledOutOn {
            GeometryReader { g in
                let w = g.size.width, x = min(axis.at(on.date) * w, w - 16)
                CoolBar(item: item, height: 16).frame(width: w - x).offset(x: x)
                ForEach(Array(item.earlierTries.enumerated()), id: \.offset) { _, d in
                    // Two tries close together still show as two.
                    Circle().strokeBorder(Palette.quiet, lineWidth: 2).frame(width: 10, height: 10).offset(x: min(axis.at(d.date) * w, max(0, x - 12)), y: 3)
                }
            }
            .frame(height: 16)
        } else {
            WhenField(item: item).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var end: some View {
        if isMonths {
            Pill(item.isRetesting ? "Continue" : item.minutes.map { "Try again · \(TryRow.minutes($0))" } ?? "Try again", .commit, small: true, action: again)
        } else {
            Text(item.state == .never ? "Never" : item.changed.isEmpty ? "" : "\(item.changed.count) new").font(.system(size: 14)).foregroundStyle(Palette.ink3)
        }
    }

    private var spoken: String {
        [item.title, item.tryTotal, item.state == .never ? "never again" : item.age().map { $0 < 1 ? "this month" : "\(item.standing() ?? "") ago" } ?? "date unknown",
         item.changed.isEmpty ? nil : "\(item.changed.count) new"].compactMap { $0 }.joined(separator: ", ")
    }
}
