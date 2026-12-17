import AppKit
import SiftCore
import SwiftUI

/// List + detail for one Intent, Problems or Ideas (Main.dc.html).
struct SortedView: View {
    @Environment(AppModel.self) private var model
    let section: Section
    @Binding var selected: String?
    @LocalState private var query = ""

    var body: some View {
        let all = model.items(for: section)
        let shown = filtered(all)
        HStack(spacing: 0) {
            ItemList(title: section.title, waiting: all.count, items: shown, query: $query, selected: $selected)
                .frame(width: 356)
                .background(Palette.list)
                .overlay(alignment: .trailing) { Rectangle().fill(Palette.hairline.opacity(0.8)).frame(width: 0.5) }
            Group {
                if let id = selected ?? shown.first?.id, let item = model.item(id) {
                    ItemDetail(item: item).id(item.id)
                } else {
                    EmptyDetail(section: section)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.content)
        }
        .onChange(of: section) { query = "" }
    }

    private func filtered(_ items: [Item]) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.why.localizedCaseInsensitiveContains(q)
                || $0.tags.contains { $0.localizedCaseInsensitiveContains(q) } || ($0.url ?? "").localizedCaseInsensitiveContains(q)
        }
    }
}

struct EmptyDetail: View {
    let section: Section
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle").font(.system(size: 36)).foregroundStyle(Palette.green)
            Text("Nothing in \(section.title)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.label)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ItemList: View {
    let title: String
    let waiting: Int
    let items: [Item]
    @Binding var query: String
    @Binding var selected: String?
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var listFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.2)
                    .foregroundStyle(Palette.label)
                Text("\(waiting) waiting")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                Spacer()
                search
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { item in
                            ItemRow(item: item, on: item.id == current)
                                .id(item.id)
                                .onTapGesture { selected = item.id; listFocused = true }
                                .accessibilityAction { selected = item.id }
                                .contextMenu {
                                    if let s = item.url, let u = URL(string: s) { Button("Open Source") { NSWorkspace.shared.open(u) } }
                                    Button("Delete") { model.delete(item) }
                                }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onKeyPress(.downArrow) { move(1, proxy); return .handled }
                .onKeyPress(.upArrow) { move(-1, proxy); return .handled }
                // ⌫ arrives as DEL (0x7F) on macOS.
                .onKeyPress(phases: .down) { press in
                    guard ["\u{7F}", "\u{08}"].contains(press.characters) || press.key == .deleteForward, press.modifiers.isEmpty,
                          let id = current, let item = items.first(where: { $0.id == id }) else { return .ignored }
                    selected = id // so the neighbour is selected next, also when nothing was clicked yet
                    model.delete(item)
                    return .handled
                }
            }
        }
    }

    private var current: String? { selected ?? items.first?.id }

    private func move(_ d: Int, _ proxy: ScrollViewProxy) {
        guard !items.isEmpty else { return }
        let i = items.firstIndex { $0.id == current } ?? 0
        let next = items[max(0, min(items.count - 1, i + d))].id
        selected = next
        proxy.scrollTo(next)
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium))
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .frame(width: 70)
                .foregroundStyle(Palette.label)
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .siftGlass(in: Capsule(), reduceTransparency: reduceTransparency)
    }
}

struct ItemRow: View {
    let item: Item
    let on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(item.kind.title).fontWeight(.semibold)
                Text("·")
                Text(item.source == .web ? (item.displayURL ?? "Web") : item.source.title).lineLimit(1)
                Spacer()
                Text(Self.when(item.created))
            }
            .font(.system(size: 11))
            .foregroundStyle(on ? Color.white.opacity(0.8) : Palette.secondary)
            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? Color.white : Palette.label)
                .lineSpacing(1)
                .lineLimit(2)
            let sub = item.why.isEmpty ? (item.status == .new ? "Sorting…" : "") : item.why
            if !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(on ? Color.white.opacity(0.88) : Palette.secondary)
                    .lineSpacing(1)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(on ? Palette.accent : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    /// "2h", "Yesterday", "3d".
    static func when(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 3600 { return "\(max(1, Int(s / 60)))m" }
        if s < 86400 && Calendar.current.isDateInToday(d) { return "\(Int(s / 3600))h" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        return "\(max(1, Int(s / 86400)))d"
    }
}
