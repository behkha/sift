import SiftCore
import SwiftUI

/// Reads the latest Brief of one kind in serif. `kind` is a Recipe id or `Brief.project`.
struct BriefView: View {
    @Environment(AppModel.self) private var model
    let kind: String

    var body: some View {
        let brief = model.latest(kind)
        let recipe = model.recipe(kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(brief.map { $0.created.formatted(date: .complete, time: .omitted) } ?? "No Brief yet")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.secondary)
                    HStack(spacing: 8) {
                        Text(recipe?.name ?? "Project briefs")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(Palette.label)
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
            Briefer.shared.write(kind, item: item) { result in
                if case .success = result, kind == Brief.project { AppModel.shared.section = .brief(kind) }
            }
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
