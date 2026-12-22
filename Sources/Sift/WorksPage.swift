import SiftCore
import SwiftUI

/// Works: what was tried and was worth it, by month, with what the user said of it, editable in place.
struct WorksPage: View {
    @Environment(AppModel.self) private var model
    @LocalState private var cursor = ListCursor()
    @FocusState private var focused: Bool

    var body: some View {
        let items = model.works
        ScrollViewReader { proxy in
            PageScroll {
                PageTitle(text: "Works", count: items.count).frame(height: 40)
                ForEach(Self.months(items), id: \.title) { m in
                    SectionTitle(m.title)
                    RowBlock(m.items) { i in
                        row(i, open: { model.show(i, in: items) }).contextMenu { ItemMenu(item: i) }
                    }
                }
            }
            .listKeys(items, cursor, focused: $focused, proxy: proxy)
        }
        .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask what came of something", origin: "Works") }
    }

    private func row(_ i: Item, open: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            ItemMark(item: i)
            VStack(alignment: .leading, spacing: 2) {
                Button(action: open) {
                    Text(i.title).font(.system(size: 15)).foregroundStyle(Palette.ink).lineLimit(1).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                WordsField(item: i, prompt: "What came of it?", size: 15, autofocus: model.askingWords == i.id)
            }
            Spacer(minLength: 0)
            Text((i.doneAt ?? i.created).shortDay).font(.system(size: 14)).foregroundStyle(Palette.ink3).monospacedDigit().fixedSize()
        }
        .frame(height: 70)
        .rowLight(on: cursor.id == i.id, hovering: false)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
    }

    /// One group per month, newest first; the year only when it is another one.
    static func months(_ items: [Item], now: Date = Date()) -> [(title: String, items: [Item])] {
        var out: [(title: String, items: [Item])] = []
        for i in items {
            let d = i.doneAt ?? i.created
            let t = Calendar.current.isDate(d, equalTo: now, toGranularity: .year) ? d.formatted(.dateTime.month(.wide)) : d.monthAndYear
            if out.last?.title == t { out[out.count - 1].items.append(i) } else { out.append((t, [i])) }
        }
        return out
    }
}
