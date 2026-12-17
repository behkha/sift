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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let opened, let item = model.item(opened.item) {
                    Button { model.reveal(item.id) } label: {
                        Label(item.title, systemImage: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.accent).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(brief.map { $0.created.formatted(date: .complete, time: .omitted) } ?? "No Brief yet")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.secondary)
                    HStack(spacing: 8) {
                        Text(recipe?.name ?? brief?.title ?? "Project briefs")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(Palette.label)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let recipe {
                            Button("Edit") { model.editing = RecipeDraft(recipe: recipe, isNew: false) }
                                .buttonStyle(.glass)
                                .controlSize(.large)
                            BriefButton(kind: kind).buttonStyle(.glassProminent)
                        }
                    }
                }
                if let recipe { RecipeSentence(recipe: Binding(get: { recipe }, set: { model.save($0) })) }
                if let f = model.briefFailures[kind] {
                    HStack(spacing: 10) {
                        Label(f.note, systemImage: "exclamationmark.triangle")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.warning)
                        if f.needsSettings { Button("Open Settings") { model.section = .settings }.buttonStyle(.glass) }
                    }
                }
                if let lede = brief?.lede, !lede.isEmpty {
                    Label(lede, systemImage: "sparkle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.brief)
                }
                ForEach(brief?.sections ?? [], id: \.self) { BriefSectionView(section: $0) }
            }
            .padding(.horizontal, 64)
            .padding(.top, 56)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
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
    var item: Item? = nil

    var body: some View {
        let _ = model.briefTick
        let writing = Briefer.shared.isWriting(kind)
        Button {
            model.briefFailures[kind] = nil
            // A project brief is written in the background; the user stays on the Item (its toolbar opens it).
            Briefer.shared.write(kind, item: item)
        } label: {
            HStack(spacing: 6) {
                if writing { ProgressView().controlSize(.small) }
                Text(writing ? "Writing…" : (kind == Brief.project ? "Write project brief" : "Write now"))
            }
        }
        .controlSize(.large)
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
            if let brief { model.openedBrief = (brief.id, item.id); model.section = .brief(Brief.project) }
            else { asked = true; model.briefFailures[Brief.project] = nil; Briefer.shared.write(Brief.project, item: item) }
        } label: {
            Group {
                if writing { ProgressView().controlSize(.small) } else { Image(systemName: has ? "doc.text" : "sparkle") }
            }
            .frame(width: 34, height: 30)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(writing)
        .help(writing ? "Writing the project brief" : has ? "Open project brief" : "Write project brief")
        .accessibilityLabel(writing ? "Writing the project brief" : has ? "Open project brief" : "Write project brief")
        // The button is small and the user stayed on the Item: a failed write must say so.
        .alert("The project brief wasn’t written", isPresented: Binding(get: { failure != nil },
                                                                       set: { if !$0 { asked = false; model.briefFailures[Brief.project] = nil } })) {
            if failure?.needsSettings == true { Button("Open Settings") { model.section = .settings } }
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
