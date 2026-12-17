import SiftCore
import SwiftUI

/// Home (Today.dc.html): the first Brief in the sidebar fills the page; Triage and the next Briefs are on the right.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    var go: (Section) -> Void

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 48) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.secondary)
                        Text("Today")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(Palette.label)
                    }
                    digest
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                aside
                    .frame(width: 300)
                    .padding(.top, 62)
            }
            .padding(.horizontal, 64)
            .padding(.top, 56)
            .padding(.bottom, 40)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    // MARK: Left column

    /// The Brief, or before its first run its Items, one section per Story.
    private func content(_ r: Recipe) -> (lede: String, sections: [BriefSection]) {
        if let b = model.latest(r.id), !b.sections.isEmpty { return (b.lede, b.sections) }
        let pool = r.pool(model.items).filter { $0.status != .done }
        var groups: [(key: String, items: [Item])] = []
        for item in pool {
            let key = item.story ?? item.id
            if let i = groups.firstIndex(where: { $0.key == key }) { groups[i].items.append(item) }
            else { groups.append((key, [item])) }
        }
        let secs = groups.sorted { $0.items.count > $1.items.count }.prefix(6).map { g -> BriefSection in
            let first = g.items[0]
            return BriefSection(title: g.items.count > 1 ? (storyTitle(g.key) ?? first.title) : first.title,
                                body: first.summary.isEmpty ? first.why : first.summary, items: g.items.map(\.id))
        }
        return (pool.isEmpty ? "" : "\(pool.count) saved", Array(secs))
    }

    @ViewBuilder
    private var digest: some View {
        if let lead = model.recipes.first {
            let c = content(lead)
            briefLink(lead, c.lede.isEmpty ? lead.name : "\(lead.name) · \(c.lede)")
            if c.sections.isEmpty {
                Text("Nothing here yet.")
                    .font(.serif(15))
                    .foregroundStyle(Palette.secondary)
            }
            ForEach(c.sections, id: \.self) { BriefSectionView(section: $0) }
        } else {
            Button("New Brief") { model.newRecipe() }.buttonStyle(.glass).controlSize(.large)
        }
    }

    private func briefLink(_ r: Recipe, _ title: String) -> some View {
        Button { go(.brief(r.id)) } label: {
            Label(title, systemImage: "sparkle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.brief)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Right column

    private var aside: some View {
        VStack(alignment: .leading, spacing: 22) {
            let count = model.triage.count
            Button { go(.triage) } label: {
                HStack {
                    Text(count == 0 ? "Triage is clear" : "Triage \(count) \(count == 1 ? "item" : "items")")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text("⌘T").font(.system(size: 14, weight: .medium)).opacity(0.85)
                }
                .padding(.horizontal, 2)
                .frame(height: 30)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(count == 0)

            ForEach(model.recipes.dropFirst().prefix(3)) { r in
                let secs = content(r).sections.prefix(3)
                if !secs.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        briefLink(r, r.name)
                        ForEach(Array(secs), id: \.self) { sec in
                            Button { go(.brief(r.id)) } label: {
                                Text(sec.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.label)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .overlay(alignment: .bottom) { Rectangle().fill(Palette.hairline).frame(height: 0.5) }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func storyTitle(_ id: String) -> String? {
        model.library.loadStories().first { $0.id == id }?.title
    }
}
