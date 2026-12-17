import SiftCore
import SwiftUI

/// Done (DonePage.dc.html): what came of each finished Item, by week (This week, Last week, then by month). Only Items
/// in an Intent you start; expired news is not listed. The outcome is editable in place; a click opens the Item.
struct DoneSection: View {
    @Environment(AppModel.self) private var model
    @Binding var selected: String?

    var body: some View {
        let items = model.doneItems
        if let sel = selected, let item = model.item(sel) {
            HStack(spacing: 0) {
                ItemList(intent: nil, title: "Done", symbol: "checkmark.circle.fill", items: items, selected: $selected) { selected = nil }
                    .frame(width: 290)
                    .background(Palette.list)
                    .overlay(alignment: .trailing) { Rectangle().fill(Palette.hairline.opacity(0.8)).frame(width: 0.5) }
                ItemDetail(item: item)
                    .id(item.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Palette.content)
            }
            .onExitCommand { selected = nil }
        } else {
            DonePage(items: items) { selected = $0 }
        }
    }
}

struct DonePage: View {
    @Environment(AppModel.self) private var model
    let items: [Item]
    var open: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Done")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.label)
                    .accessibilityAddTraits(.isHeader)
                if items.isEmpty {
                    Text("Nothing finished yet.")
                        .font(.serif(16))
                        .foregroundStyle(Palette.secondary)
                        .padding(.top, 26)
                }
                ForEach(Self.groups(items), id: \.title) { g in
                    Text(g.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.secondary)
                        .padding(.top, 26)
                        .accessibilityAddTraits(.isHeader)
                    LazyVStack(spacing: 0) {
                        ForEach(g.items) { row($0) }
                    }
                }
            }
            .frame(width: 700, alignment: .leading)
            .padding(.top, 48)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask what came of something", origin: "Done") }
    }

    private func row(_ i: Item) -> some View {
        HStack(alignment: .top, spacing: 16) {
            IntentTile(intent: model.intent(i.intent), size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Button { open(i.id) } label: {
                    Text(i.step.isEmpty ? i.title : i.step)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.label)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .help(i.title)
                OutcomeField(item: i)
            }
            Spacer(minLength: 8)
            Text(Self.when(i.doneAt ?? i.created)).font(.system(size: 13)).foregroundStyle(Palette.secondary)
        }
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { Hairline() }
        .contextMenu {
            Button("Open") { open(i.id) }
            Button("Reopen") { model.reopen(i) }
        }
    }

    /// This week, Last week, then one group per month, newest first.
    static func groups(_ items: [Item], now: Date = Date()) -> [(title: String, items: [Item])] {
        let cal = Calendar.current
        var out: [(title: String, items: [Item])] = []
        for i in items {
            let d = i.doneAt ?? i.created
            let title: String
            if cal.isDate(d, equalTo: now, toGranularity: .weekOfYear) { title = "This week" }
            else if let last = cal.date(byAdding: .weekOfYear, value: -1, to: now), cal.isDate(d, equalTo: last, toGranularity: .weekOfYear) {
                title = "Last week"
            } else { title = d.formatted(.dateTime.month(.wide).year()) }
            if let n = out.firstIndex(where: { $0.title == title }) { out[n].items.append(i) } else { out.append((title, [i])) }
        }
        return out
    }

    /// "Today", "Yesterday", "Tuesday", "3 Dec".
    static func when(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        if Date().timeIntervalSince(d) < 6 * 86400 { return d.formatted(.dateTime.weekday(.wide)) }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }
}

extension AppModel {
    /// Finished Items in an Intent you start, newest first. Expired news and Items whose Intent is gone are left out.
    var doneItems: [Item] {
        // Expired news is left out; something the user finished stays, even when its Intent was deleted since.
        let startable = Set(intents.filter(\.canStart).map(\.id)), known = intentIDs
        return items.filter { i in
            i.status == .done && (startable.contains(i.intent ?? "")
                || (!known.contains(i.intent ?? "") && (i.started != nil || !(i.outcome ?? "").isEmpty)))
        }
            .sorted { ($0.doneAt ?? $0.created) > ($1.doneAt ?? $1.created) }
    }
}
