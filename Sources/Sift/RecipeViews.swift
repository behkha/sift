import SiftCore
import SwiftUI

/// "From Know, Read saved in the last 7 days written every Sunday": what a Brief is made of, and the way to change it.
struct RecipeSentence: View {
    @Binding var recipe: Recipe
    @LocalState private var choosing = false
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 7) {
            Text("From")
            Button { choosing = true } label: { PopLabel(recipe.fromPhrase(model.intents), tinted: true) }
                .buttonStyle(.plain)
                .popover(isPresented: $choosing, arrowEdge: .bottom) { feeds }
                .accessibilityLabel("From \(recipe.fromPhrase(model.intents))")
            Text(recipe.days == nil ? "saved" : "saved in the")
            Menu {
                ForEach([1, 7, 14, 30, 90, nil] as [Int?], id: \.self) { d in
                    Toggle(Recipe.daysPhrase(d), isOn: Binding(get: { recipe.days == d }, set: { _ in recipe.days = d }))
                }
            } label: { PopLabel(Recipe.daysPhrase(recipe.days), tinted: true) }
            .accessibilityLabel("Saved in the \(Recipe.daysPhrase(recipe.days))")
            Text("written")
            Menu {
                ForEach(Schedule.allCases, id: \.self) { s in
                    Toggle(s.phrase, isOn: Binding(get: { recipe.every == s }, set: { _ in recipe.every = s }))
                }
            } label: { PopLabel(recipe.every.phrase, tinted: true) }
            .accessibilityLabel("Written \(recipe.every.phrase)")
        }
        .popMenus()
        .fixedSize()
        .font(.system(size: 13))
        .foregroundStyle(Palette.body)
    }

    private var feeds: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.intents) { f in
                let on = recipe.from.contains(f.id)
                Toggle(f.name, isOn: Binding(get: { on }, set: { add in
                    recipe.from = model.intents.map(\.id).filter { $0 == f.id ? add : recipe.from.contains($0) }
                }))
                // A Brief needs something to read.
                .disabled(on && recipe.from.count == 1)
            }
        }
        .toggleStyle(.checkbox)
        .foregroundStyle(Palette.label)
        .padding(16)
        .background(Palette.content)
        .presentationBackground(Palette.content)
    }
}

/// A Brief being made or changed in the sheet.
struct RecipeDraft: Identifiable {
    var recipe: Recipe
    var isNew: Bool
    let id = UUID()
}

/// New Brief (with templates) and Edit Brief share this sheet.
struct RecipeEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @LocalState private var recipe: Recipe
    @LocalState private var template = Recipe.templates[0].id
    @FocusState private var nameFocused: Bool

    init(draft: RecipeDraft) {
        isNew = draft.isNew
        _recipe = LocalState(initialValue: draft.recipe)
    }

    var body: some View {
        HStack(spacing: 0) {
            if isNew { templates }
            VStack(alignment: .leading, spacing: 16) {
                TextField("Name", text: $recipe.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .bold))
                    .focused($nameFocused)
                RecipeSentence(recipe: $recipe)
                TextEditor(text: $recipe.instructions)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 170)
                    .background(Palette.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if recipe.instructions.isEmpty {
                            Text("What should Claude write?")
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.secondary)
                                .padding(.leading, 13)
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Instructions")
                HStack(spacing: 8) {
                    if !isNew {
                        Button("Delete", role: .destructive) { dismiss(); model.delete(recipe) }.foregroundStyle(Palette.problem)
                    }
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(isNew ? "Create" : "Save", action: save)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(recipe.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .controlSize(.large)
            }
            .padding(22)
            .frame(minWidth: 560)
        }
        .background(Palette.content)
        .onAppear { nameFocused = true }
    }

    private var templates: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Recipe.templates) { t in
                let on = template == t.id
                Button {
                    template = t.id
                    recipe = t
                    if t.name.isEmpty { nameFocused = true }
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.name.isEmpty ? "Blank" : t.name).font(.system(size: 13, weight: .semibold))
                        if !t.name.isEmpty {
                            Text(t.fromPhrase(model.intents)).font(.system(size: 12)).opacity(on ? 0.9 : 0.75).lineLimit(1)
                        }
                    }
                    .foregroundStyle(on ? Color.white : Palette.label)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(on ? Palette.accent : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 230)
        .background(Palette.well)
    }

    private func save() {
        var r = recipe
        r.name = r.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !r.name.isEmpty else { return }
        if isNew {
            r.id = model.library.newRecipeID(name: r.name)
            r.order = (model.recipes.map(\.order).filter { $0 < Int.max }.max() ?? -1) + 1
        }
        model.save(r)
        if isNew { model.section = .brief(r.id) }
        dismiss()
    }
}

/// The posts, pages and own notes a section came from. Click opens the source; own notes open in Sift.
struct SourceChips: View {
    @Environment(AppModel.self) private var model
    let items: [Item]
    private let most = 3

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items.prefix(most)) { chip($0) }
            if items.count > most {
                Menu {
                    ForEach(items.dropFirst(most)) { i in Button(i.title) { open(i) } }
                } label: { label("+\(items.count - most)", symbol: nil) }
                .popMenus()
                .accessibilityLabel("\(items.count - most) more sources")
            }
        }
        .padding(.top, 4)
    }

    private func chip(_ i: Item) -> some View {
        Button { open(i) } label: { label(name(i), symbol: i.kind == .problem ? "exclamationmark.circle" : i.kind == .idea ? "lightbulb" : "arrow.up.right") }
            .buttonStyle(.plain)
            .help(i.title)
            .contextMenu {
                if i.url != nil { Button("Open Source") { open(i) } }
                if i.home(in: model.intentIDs) != nil { Button("Show in Sift") { model.reveal(i.id) } }
            }
            .accessibilityLabel("Source: \(i.title), \(name(i))")
    }

    private func label(_ t: String, symbol: String?) -> some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.secondary) }
            Text(t).lineLimit(1).truncationMode(.tail)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Palette.body)
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
    }

    private func name(_ i: Item) -> String {
        if i.url == nil { return i.title }
        if i.source == .x, let a = i.author { return "\(a) on X" }
        return i.displayURL ?? i.source.title
    }

    private func open(_ i: Item) {
        if let s = i.url, let u = URL(string: s) { NSWorkspace.shared.open(u) } else { model.reveal(i.id) }
    }
}

/// One section of a Brief in serif, on its own page and on Today.
struct BriefSectionView: View {
    @Environment(AppModel.self) private var model
    let section: BriefSection

    var body: some View {
        let sources = section.items.compactMap { model.item($0) }
        VStack(alignment: .leading, spacing: 6) {
            Text(section.title)
                .font(.serif(22, weight: .semibold))
                .foregroundStyle(Palette.label)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Text(markdown: section.body)
                .font(.serif(15))
                .foregroundStyle(Palette.body)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !sources.isEmpty {
                SourceChips(items: sources)
            } else if !section.meta.isEmpty {
                Text(section.meta).font(.system(size: 12)).foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.hairline).frame(height: 0.5) }
    }
}
