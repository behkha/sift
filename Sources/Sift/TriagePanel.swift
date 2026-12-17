import AppKit
import SiftCore
import SwiftUI

/// Menu bar Triage (PanelCard.dc.html): one card at a time, the AI's guess filled,
/// keys 1-5 pick an Intent, ↩ accept, ⌫ drop, the next card springs in.
/// Two cards peek below the current one (approved 2026-12-15).
struct TriagePanel: View {
    var inWindow = false
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var focused: Bool
    /// Direction the last card left in: accepted cards lift away, dropped ones fall.
    @LocalState private var dropping = false
    /// Total at the start of this pass, for "1 of 4".
    @LocalState private var passTotal = 0
    @LocalState private var passDone = 0

    var body: some View {
        let queue = model.triage
        VStack(alignment: .leading, spacing: 14) {
            header(queue)
            if let current = queue.first {
                stack(current, next: Array(queue.dropFirst().prefix(2)))
                IntentRow(item: current) { pick($0, current) }
            } else {
                allSorted
            }
            if let note = model.sorterNote {
                Button { if model.sorterNeedsSettings { openSettings() } else { model.resumeSorting() } } label: {
                    Label(note, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(model.sorterNeedsSettings ? "Open Settings" : "Retry sorting now")
            }
            footer
        }
        .padding(16)
        .frame(width: 360)
        .background {
            if inWindow {
                // Solid content: the same panel shape on a grey well, so the white card reads.
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Palette.well)
            } else {
                Color.clear.siftGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous),
                                      reduceTransparency: reduceTransparency, frosted: true, wash: 0.7)
            }
        }
        .padding(inWindow ? 0 : 16)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { startPass(queue.count) }
        .onChange(of: model.panelOpens) { startPass(model.triage.count) }
        .onKeyPress(phases: .down) { press in handle(press, queue.first) }
    }

    // MARK: Parts

    private func header(_ queue: [Item]) -> some View {
        HStack(spacing: 8) {
            Text("Triage")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.label)
            if !queue.isEmpty {
                Text("\(min(passDone + 1, max(passTotal, queue.count))) of \(max(passTotal, passDone + queue.count))")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            if !inWindow { moreMenu }
        }
    }

    private var moreMenu: some View {
        Group {
            Menu {
                Button("Open Sift") { openMain() }
                Button("Capture…") { CaptureController.shared.show() }
                Divider()
                Picker("Appearance", selection: Binding(
                    get: { model.settings.appearance },
                    set: { var s = model.settings; s.appearance = $0; model.saveSettings(s) })) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title) }
                }
                Button("Settings…") { openSettings() }
                if model.sorterNote != nil { Button("Sort now") { model.resumeSorting() } }
                Divider()
                Button("Quit Sift") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
    }

    private func stack(_ current: Item, next: [Item]) -> some View {
        ZStack(alignment: .top) {
            TriageCard(item: current)
                // Card backs for the next Items, sized like this card, each lower, narrower and softer.
                .background(alignment: .top) {
                    ZStack(alignment: .top) {
                        ForEach(Array(next.indices.reversed()), id: \.self) { i in
                            let depth = CGFloat(i + 1)
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Palette.card)
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5))
                                .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                                .opacity(1 - 0.3 * (depth - 1))
                                .scaleEffect(x: 1 - 0.045 * depth, y: 1, anchor: .top)
                                .offset(y: 6 * depth)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .id(current.id)
                .transition(cardTransition)
                .onTapGesture(count: 2) { open(current) }
        }
        .padding(.bottom, CGFloat(next.count) * 6)
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: current.id)
    }

    private var cardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .offset(y: 14).combined(with: .scale(scale: 0.97, anchor: .top)).combined(with: .opacity),
            removal: .offset(y: dropping ? 30 : -24).combined(with: .opacity).combined(with: .scale(scale: 0.96))
        )
    }

    private var allSorted: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Palette.green)
                .symbolEffect(.bounce, value: passDone)
            Text("All sorted")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.label)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private var footer: some View {
        HStack {
            Text("↩ Accept"); Spacer(); Text("⌫ Drop"); Spacer(); Text("Space Open"); Spacer(); Text("⌘N Capture")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondary)
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(Palette.hairline.opacity(0.8)).frame(height: 0.5) }
    }

    // MARK: Actions

    private func startPass(_ count: Int) {
        focused = true
        passTotal = count
        passDone = 0
    }

    private func pick(_ intent: Intent, _ item: Item) {
        dropping = false
        advance { model.accept(item, as: intent) }
    }

    private func advance(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) {
            change()
            passDone += 1
        }
    }

    private func handle(_ press: KeyPress, _ current: Item?) -> KeyPress.Result {
        if press.modifiers.contains(.command), press.characters == "n" {
            CaptureController.shared.show(); return .handled
        }
        guard let current else { return .ignored }
        if let n = Int(press.characters), (1...5).contains(n) {
            pick(Intent.allCases[n - 1], current); return .handled
        }
        // ⌫ arrives as DEL (0x7F) on macOS; match the raw character as well as the key.
        if press.key == .delete || press.key == .deleteForward || press.characters == "\u{7F}" || press.characters == "\u{08}" {
            dropping = true
            advance { model.drop(current) }
            return .handled
        }
        switch press.key {
        case .return:
            pick(current.intent ?? .reference, current); return .handled
        case .delete, .deleteForward:
            dropping = true
            advance { model.drop(current) }
            return .handled
        case .space:
            open(current); return .handled
        default:
            return .ignored
        }
    }

    private func open(_ item: Item) {
        if let s = item.url, let url = URL(string: s) { NSWorkspace.shared.open(url) } else { openMain() }
    }

    private func openSettings() {
        StatusItemController.shared.close()
        WindowOpener.settings()
    }

    private func openMain() {
        StatusItemController.shared.close()
        WindowOpener.main()
    }
}

struct TriageCard: View {
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(Text(item.kind.title).fontWeight(.semibold)) · \(sourceLabel)")
                .font(.system(size: 11))
                .foregroundStyle(Palette.secondary)
            Text(item.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.label)
                .lineSpacing(2)
                .lineLimit(3)
            if !item.why.isEmpty {
                Text(item.why)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.body)
                    .lineSpacing(3)
                    .lineLimit(4)
            }
            if let unsure = item.unsure {
                Text(unsure)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        .accessibilityElement(children: .combine)
    }

    private var sourceLabel: String {
        item.source == .web ? (item.displayURL ?? "Web") : item.source.title
    }
}

struct IntentRow: View {
    let item: Item
    var onPick: (Intent) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Intent.allCases) { intent in
                IntentButton(intent: intent, guessed: intent == item.intent) { onPick(intent) }
            }
        }
    }
}

struct IntentButton: View {
    let intent: Intent
    let guessed: Bool
    var action: () -> Void
    @LocalState private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(intent.shortTitle).font(.system(size: 13, weight: .semibold))
                Text("\(intent.key)").font(.system(size: 11, weight: .medium)).opacity(0.7)
            }
            .foregroundStyle(guessed ? Color.white : Palette.label)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(guessed ? AnyShapeStyle(Palette.tint(intent)) : AnyShapeStyle(Palette.card.opacity(0.75)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline.opacity(0.8), lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(PressScale())
        .scaleEffect(hovering && !reduceMotion ? 1.05 : 1)
        .animation(reduceMotion ? nil : .bouncy(duration: 0.25), value: hovering)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(intent.title), key \(intent.key)\(guessed ? ", Sift's guess" : "")")
    }
}

/// Shrinks a little while pressed.
struct PressScale: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}
