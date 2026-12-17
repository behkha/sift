import AppKit
import SiftCore
import SwiftUI

/// Making or changing an Intent (IntentPaint.dc.html, "Paint it"): the top is painted in the chosen colour, with the icon,
/// the name and a sentence whose blanks are the fields. Swatches, an icon grid and a symbol or emoji field below.
/// Fun, all off under Reduce Motion: the colour floods in, the icon bounces and tilts, the dice rolls icon and colour,
/// and the icon follows the name as it is typed until one is picked by hand.
struct IntentMaker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    let draft: IntentDraft
    @LocalState private var intent: Intent
    @LocalState private var tilt: Double = 0
    /// Set once the user picks an icon: then typing the name no longer changes it.
    @LocalState private var pickedByHand: Bool
    @LocalState private var symbolQuery = ""
    @LocalState private var bounce = 0
    @FocusState private var focus: Field?

    private enum Field: Hashable { case name, about, start, symbol }

    init(draft: IntentDraft) {
        self.draft = draft
        _intent = LocalState(initialValue: draft.intent)
        _pickedByHand = LocalState(initialValue: !draft.isNew)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(scheme == .dark ? 0.72 : 0.45)
                // A click outside closes only an untouched maker: typed words are never lost that way.
                .onTapGesture { if intent == draft.intent { cancel() } }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                painted
                below
            }
            .frame(width: 820, height: 584)
            .background(Palette.list)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.6), radius: 50, y: 40)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(draft.isNew ? "New Intent" : "Edit \(draft.intent.name)")
            .accessibilityAddTraits(.isModal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onExitCommand { cancel() }
        .onAppear {
            // An empty name takes the keyboard; a filled one is left as it is (focus would select all of it).
            if intent.name.isEmpty { focus = .name }
            // macOS selects a field's text on focus; put the caret at the end, as the mockup shows.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
                editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
            }
        }
        .onChange(of: intent.name) { follow(intent.name) }
    }

    private var ink: Color { Palette.ink(on: intent.color) }

    // MARK: The painted top

    private var painted: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .center, spacing: 24) {
                IntentGlyph(icon: intent.icon, size: 80, weight: .light)
                    .frame(width: 96, height: 96)
                    .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : bounce)
                    .rotationEffect(.degrees(reduceMotion ? 0 : tilt))
                    .accessibilityLabel("Icon \(intent.icon)")
                TextField("", text: $intent.name, prompt: Text("Name").foregroundStyle(ink.opacity(0.8)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 60, weight: .bold))
                    .tracking(-1.8)
                    .focused($focus, equals: .name)
                    .onSubmit(save)
                    .accessibilityLabel("Name")
                VStack {
                    Button(action: roll) {
                        Image(systemName: "dice")
                            .font(.system(size: 22, weight: .medium))
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.16), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressScale())
                    .help("Surprise me")
                    .accessibilityLabel("Surprise me")
                    Spacer()
                }
            }
            .frame(height: 96)
            sentence
        }
        .foregroundStyle(ink)
        .tint(ink)
        .padding(.horizontal, 38)
        .padding(.top, 36)
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.tint(intent.color))
    }

    /// “[what goes here] go here. When I start one, Claude should [start]. If I leave it, [left].” A clause per line.
    private var sentence: some View {
        VStack(alignment: .leading, spacing: 10) {
            // A clause per line; a long blank takes its own line under its words instead of hanging beside them.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    blank($intent.about, "what", .about, oneLine: true)
                    Text("go here.").fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    blank($intent.about, "what", .about)
                    Text("go here.").fixedSize()
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("When I start one, Claude should").fixedSize()
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        blank($intent.start, "nothing, I keep these", .start, oneLine: true)
                        Text(".")
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("When I start one, Claude should").fixedSize()
                    blank($intent.start, "nothing, I keep these", .start)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("If I leave it,").fixedSize()
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                Menu {
                    ForEach(Intent.Left.choices, id: \.self) { l in
                        Toggle(l.phrase, isOn: Binding(get: { intent.left == l }, set: { _ in intent.left = l }))
                    }
                } label: {
                    Text(intent.left.phrase)
                        .padding(.bottom, 2)
                        .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.5)).frame(height: 2) }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("If I leave it, \(intent.left.phrase)")
                Text(".")
                }
            }
        }
        .font(.system(size: 24, weight: .medium))
    }

    /// A blank in the sentence: as wide as its words (a hidden copy sizes it), wrapping up to three lines. The placeholder
    /// is drawn here, in the ink, because a field's own placeholder ignores the colour on a painted surface.
    private func blank(_ text: Binding<String>, _ placeholder: String, _ f: Field, oneLine: Bool = false) -> some View {
        Text(text.wrappedValue.isEmpty ? placeholder : text.wrappedValue)
            .lineLimit(oneLine ? 1 : 3)
            .fixedSize(horizontal: oneLine, vertical: true)
            .padding(.trailing, 16)
            .hidden()
            .frame(minWidth: 40, alignment: .leading)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    if text.wrappedValue.isEmpty { Text(placeholder).foregroundStyle(ink.opacity(0.8)).lineLimit(1).allowsHitTesting(false) }
                    TextField("", text: text, prompt: Text(""), axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...3)
                        .focused($focus, equals: f)
                        .accessibilityLabel(f == .about ? "What goes here" : "When I start one, Claude should")
                }
            }
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.5)).frame(height: 2) }
    }

    // MARK: Below: swatches, icons, the symbol field, buttons

    private var below: some View {
        VStack(spacing: 20) {
            HStack(spacing: 0) {
                ForEach(IntentColor.allCases, id: \.self) { c in
                    swatch(c)
                    if c != IntentColor.allCases.last { Spacer(minLength: 0) }
                }
            }
            icons
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13))
                    TextField("", text: $symbolQuery, prompt: Text("Any symbol or emoji").foregroundStyle(Palette.body))
                        .textFieldStyle(.plain)
                        .focused($focus, equals: .symbol)
                        .onChange(of: symbolQuery) { useTyped() }
                        .onSubmit { useTyped(exactOnly: false) }
                        .accessibilityLabel("Any symbol or emoji")
                }
                .font(.system(size: 13))
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, 14)
                .frame(width: 190, height: 36)
                .background(Palette.label.opacity(0.07), in: Capsule())
                Spacer()
                if !draft.isNew {
                    Button("Delete") { model.makingIntent = nil; model.delete(draft.intent) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.problem)
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10)
                        .disabled(model.intents.count < 2)
                }
                QuietButton("Cancel", big: true) { cancel() }
                    .keyboardShortcut(.cancelAction)
                FilledButton(title: draft.isNew ? "Create" : "Save", big: true, action: save)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(intent.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(intent.name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
            }
        }
        .padding(.horizontal, 38)
        .padding(.top, 24)
        .padding(.bottom, 22)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func swatch(_ c: IntentColor) -> some View {
        let on = intent.color == c
        return Button { paint(c) } label: {
            Circle()
                .fill(Palette.tint(c))
                .frame(width: 30, height: 30)
                .padding(5)
                .overlay(Circle().strokeBorder(on ? Palette.tint(c) : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(c.rawValue.capitalized)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var icons: some View {
        let names = SymbolCatalog.search(Intent.isEmoji(symbolQuery) ? "" : symbolQuery)
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 12), spacing: 5) {
                // Redrawn for each icon, so the selection always follows it (none for an emoji).
                ForEach(names, id: \.self) { n in
                    let on = intent.icon == n
                    Button { pick(n) } label: {
                        Image(systemName: n)
                            .font(.system(size: 21))
                            .foregroundStyle(on ? ink : Palette.body)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(on ? Palette.tint(intent.color) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .help(n)
                    .accessibilityLabel(n)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .id(intent.icon)
        }
        .scrollIndicators(.automatic)
        // Two rows show, the rest scroll; the field below filters them.
        .frame(height: 89)
    }

    // MARK: Actions

    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: 0.35) }

    private func paint(_ c: IntentColor) { withAnimation(motion) { intent.color = c } }

    private func pick(_ icon: String) {
        pickedByHand = true
        setIcon(icon, tilt: tilt == 0 ? -8 : 0)
    }

    private func setIcon(_ icon: String, tilt t: Double) {
        guard icon != intent.icon else { return }
        withAnimation(reduceMotion ? nil : .bouncy(duration: 0.35)) {
            intent.icon = icon
            tilt = t
        }
        bounce += 1
    }

    private func roll() {
        let colors = IntentColor.allCases.filter { $0 != intent.color }
        let icons = SymbolCatalog.available.map(\.name).filter { $0 != intent.icon }
        pickedByHand = true
        withAnimation(motion) { intent.color = colors.randomElement() ?? intent.color }
        setIcon(icons.randomElement() ?? intent.icon, tilt: Double.random(in: -12...12))
    }

    /// One emoji, or an exact symbol name, becomes the icon at once; ↩ takes the first match.
    private func useTyped(exactOnly: Bool = true) {
        let q = symbolQuery.trimmingCharacters(in: .whitespaces)
        if Intent.isEmoji(q) { pick(q); return }
        if IntentGlyph.known(q), q.contains(".") || SymbolCatalog.available.contains(where: { $0.name == q }) { pick(q); return }
        if !exactOnly, let first = SymbolCatalog.search(q).first { pick(first) }
    }

    private func cancel() { model.makingIntent = nil }

    private func save() {
        guard !intent.name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.save(intent, isNew: draft.isNew)
        model.makingIntent = nil
    }
}

extension IntentMaker {
    /// The icon follows the name while the user types, until they pick one by hand.
    func follow(_ name: String) {
        guard !pickedByHand, let s = SymbolCatalog.suggest(for: name) else { return }
        setIcon(s, tilt: 0)
    }
}
