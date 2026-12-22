import SiftCore
import SwiftUI

/// Reads the latest Brief of one kind in serif. `kind` is a Recipe id or `Brief.project`.
struct BriefView: View {
    @Environment(AppModel.self) private var model
    let kind: String

    var body: some View {
        let opened = kind == Brief.project ? model.openedBrief : nil
        let brief = opened.flatMap { o in model.briefs.first { $0.id == o.brief } } ?? model.latest(kind)
        let recipe = model.recipe(kind)
        PageScroll(foot: 40) {
            Group {
                HStack(spacing: 8) {
                    if let opened, let item = model.item(opened.item) {
                        DiscButton("chevron.left", "Back to \(item.title)") { model.reveal(item.id) }
                            .keyboardShortcut(.cancelAction)
                            .padding(.trailing, 4)
                    }
                    PageTitle(text: recipe?.name ?? brief?.title ?? "Project briefs", lines: 2)
                    Spacer(minLength: 8)
                    if let recipe {
                        Pill("Edit") { model.editing = RecipeDraft(recipe: recipe, isNew: false) }
                        BriefButton(kind: kind)
                    }
                }
                .frame(minHeight: 44)
                if let recipe { RecipeSentence(recipe: Binding(get: { recipe }, set: { model.save($0) })) }
                if let f = model.briefFailures[kind] {
                    HStack(spacing: 10) {
                        Label(f.note, systemImage: "exclamationmark.triangle")
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.ink)
                        if f.needsSettings { Pill("Open Settings", small: true) { model.go(.settings) } }
                    }
                }
                Text(brief.map { b in ([b.created.longDay] + [b.lede].compactMap { $0 }.filter { !$0.isEmpty }).joined(separator: " · ") } ?? "No Brief yet")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink3)
                    .padding(.top, 6)
                ForEach(brief?.sections ?? [], id: \.self) { BriefSectionView(section: $0) }
            }
        }
    }
}

extension Claude.Failure {
    /// One short line for the window.
    var note: String {
        switch self {
        case .notInstalled: "Claude Code isn’t installed."
        case .notLoggedIn: "Claude is signed out."
        case .usageLimit: "Claude’s usage limit is reached for now."
        case .failed(let s): String(s.prefix(160))
        }
    }
}

/// Writes a Brief now (a Recipe's Brief is also written on its day).
struct BriefButton: View {
    @Environment(AppModel.self) private var model
    let kind: String

    var body: some View {
        let _ = model.briefTick
        let writing = Briefer.shared.isWriting(kind)
        Pill(writing ? "Writing…" : "Write now", .commit) {
            model.briefFailures[kind] = nil
            Briefer.shared.write(kind)
        }
        .disabled(writing)
        .help(model.briefFailures[kind]?.note ?? "")
    }
}

/// The project brief in an Item's toolbar: writes it, and once there is one, opens it (CONTRACT §4).
struct ProjectBriefTool: View {
    @Environment(AppModel.self) private var model
    let item: Item
    /// This button asked for the write, so its failure is told here.
    @LocalState private var asked = false

    var body: some View {
        let _ = model.briefTick
        let writing = Briefer.shared.isWriting(Brief.project)
        let failure = asked ? model.briefFailures[Brief.project] : nil
        let brief = model.projectBrief(for: item)
        let has = brief != nil
        Button {
            if let brief { model.go(.brief(Brief.project)); model.openedBrief = (brief.id, item.id) }
            else { asked = true; model.briefFailures[Brief.project] = nil; Briefer.shared.write(Brief.project, item: item) }
        } label: {
            if writing { ProgressView().controlSize(.small).frame(width: 40, height: 40).background(Palette.block, in: Circle()) } else { Disc(symbol: has ? "doc.text" : "sparkle") }
        }
        .buttonStyle(PressScale())
        .disabled(writing)
        .help(writing ? "Writing the project brief" : has ? "Open project brief" : "Write project brief")
        .accessibilityLabel(writing ? "Writing the project brief" : has ? "Open project brief" : "Write project brief")
        // The button is small and the user stayed on the Item: a failed write must say so.
        .alert("The project brief wasn’t written", isPresented: Binding(get: { failure != nil },
                                                                       set: { if !$0 { asked = false; model.briefFailures[Brief.project] = nil } })) {
            if failure?.needsSettings == true { Button("Open Settings") { model.go(.settings) } }
            Button("OK", role: .cancel) {}
        } message: { Text(failure?.note ?? "") }
    }
}

extension AppModel {
    /// The newest project brief written from this Item. Older files don't name it: their id ends with its title then.
    func projectBrief(for item: Item) -> Brief? {
        let suffix = "-" + Library.slug(item.title, max: 30)
        return briefs.first { $0.kind == Brief.project && ($0.item.map { $0 == item.id } ?? $0.id.hasSuffix(suffix)) }
    }
}
