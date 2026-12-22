import AppKit
import SiftCore
import SwiftUI

/// Triage (mockup "Triage, just after dropping one"): one card at a time, Sift's suggestion filled, keys 1-9 pick an Intent,
/// ↩ accept, ⌫ drop. The same in the window and in the menu bar panel; with nothing waiting, the panel shows the month's
/// retest and the first tries.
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
        VStack(alignment: .leading, spacing: inWindow ? 14 : 10) {
            header(queue)
            if let current = queue.first {
                TriageCard(item: current, big: inWindow)
                    .id(current.id)
                    .transition(cardTransition)
                    .onTapGesture(count: 2) { open(current) }
                    .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: current.id)
                IntentTiles(item: current) { pick($0, current) }
                HStack { Text("↩ Accept"); Spacer(); Text("⌫ Drop"); Spacer(); Text("Space Open") }
                    .font(.system(size: 13)).foregroundStyle(Palette.ink3)
            } else if inWindow {
                Text("All sorted").font(.serif(19)).foregroundStyle(Palette.ink3).transition(.opacity)
            } else { PanelMonth() }
            if let note = model.sorterNote {
                Button { if model.sorterNeedsSettings { openSettings() } else { model.resumeSorting() } } label: {
                    Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Palette.ink).lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(model.sorterNeedsSettings ? "Open Settings" : "Retry sorting now")
            }
            if !inWindow { NoteBar(width: 328).padding(.horizontal, -16) }
        }
        .frame(width: inWindow ? 440 : 328)
        .padding(inWindow ? 0 : 16)
        .background {
            if !inWindow {
                Color.clear.siftGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), reduceTransparency: reduceTransparency, frosted: true, wash: 0.85,
                                      color: Palette.inset)
            }
        }
        .padding(inWindow ? 0 : 16)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { startPass(queue.count) }
        .keysComeBack($focused)
        .onChange(of: model.panelOpens) { startPass(model.triage.count) }
        // The keys come back to the card once "Why not?" is answered.
        .onChange(of: model.whyNotFocused) { if !model.whyNotFocused { focused = true } }
        // The card at the moment of the key: two quick keys must not both land on the one that is already leaving.
        .onKeyPress(phases: .down) { press in handle(press, model.triage.first) }
    }

    // MARK: Parts

    private func header(_ queue: [Item]) -> some View {
        let count = "\(min(passDone + 1, max(passTotal, queue.count))) of \(max(passTotal, passDone + queue.count))"
        return HStack(spacing: 8) {
            if inWindow {
                PageTitle(text: "Triage")
                if !queue.isEmpty { Text(count).font(.system(size: 24)).tracking(-0.36).foregroundStyle(Palette.ink3).contentTransition(.numericText()) }
            } else {
                Text(queue.isEmpty ? Date().formatted(.dateTime.month(.wide)) : "Triage").font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.ink)
                    .padding(.leading, 4)
                if !queue.isEmpty { Text(count).font(.system(size: 15)).foregroundStyle(Palette.ink3).contentTransition(.numericText()) }
                Spacer()
                moreMenu
            }
        }
        .frame(height: inWindow ? 40 : 24)
    }

    private var moreMenu: some View {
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
            Image(systemName: "ellipsis").font(.system(size: 15)).foregroundStyle(Palette.ink2).frame(width: 28, height: 24).contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }

    private var cardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .offset(y: 14).combined(with: .scale(scale: 0.97, anchor: .top)).combined(with: .opacity),
            removal: .offset(y: dropping ? 30 : -24).combined(with: .opacity).combined(with: .scale(scale: 0.96))
        )
    }

    // MARK: Actions

    private func startPass(_ count: Int) {
        focused = true
        passTotal = count
        passDone = 0
    }

    private func pick(_ intent: String?, _ item: Item) {
        dropping = false
        advance { model.accept(item, as: intent) }
    }

    private func drop(_ item: Item) {
        dropping = true
        advance { model.drop(item) }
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
        // In the menu bar panel "Why not?" stands inside this view: while it is written, no key is for the card.
        guard let current, !model.whyNotFocused else { return .ignored }
        if let n = Int(press.characters), (1...9).contains(n), n <= model.intents.count {
            pick(model.intents[n - 1].id, current); return .handled
        }
        // ⌫ arrives as DEL (0x7F) on macOS; match the raw character as well as the key.
        if press.key == .delete || press.key == .deleteForward || press.characters == "\u{7F}" || press.characters == "\u{08}" {
            drop(current)
            return .handled
        }
        switch press.key {
        case .return: pick(nil, current); return .handled
        case .space: open(current); return .handled
        default: return .ignored
        }
    }

    private func open(_ item: Item) {
        if let s = item.url, let url = URL(string: s) { NSWorkspace.shared.open(url) } else { model.reveal(item.id); openMain() }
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

/// The menu bar panel with nothing to triage: the month's retest and the first tries. A click opens it in the window.
struct PanelMonth: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let open = model.picks.filter { !model.isFinishedToday($0) }
        if let no = model.retest, !model.month.isAnswered(by: no) {
            VStack(alignment: .leading, spacing: 10) {
                Button { go(no) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(no.title).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                        CoolBar(item: no, height: 8)
                        if let r = no.reason { Text(r).font(.serif(16)).foregroundStyle(Palette.ink2).lineLimit(3).direction(of: r) }
                        if !no.now.isEmpty { Text(no.now).font(.serif(16)).foregroundStyle(Palette.ink).lineLimit(3).direction(of: no.now) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { model.startItem(no); go(no) } label: {
                    Text(no.isRetesting ? "Continue" : no.minutes.map { "Try again · \(TryRow.minutes($0))" } ?? "Try again")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.onCommit)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Palette.commit, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScale())
            }
            .padding(16)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        if !open.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(open.enumerated()), id: \.element.id) { n, i in
                    if n > 0 { Hairline() }
                    Button { go(i) } label: {
                        HStack(spacing: 10) {
                            ItemMark(item: i, size: 15)
                            Text(i.step.isEmpty ? i.title : i.step).foregroundStyle(Palette.ink).lineLimit(1)
                            Spacer(minLength: 0)
                            if let m = i.minutes { Text(TryRow.minutes(m)).foregroundStyle(Palette.ink3).monospacedDigit().fixedSize() }
                        }
                        .font(.system(size: 14))
                        .frame(height: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(Palette.block, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if model.retest.map({ model.month.isAnswered(by: $0) }) ?? true {
            Text("Nothing to try").font(.serif(16)).foregroundStyle(Palette.ink3).padding(.horizontal, 4)
        }
    }

    private func go(_ i: Item) {
        StatusItemController.shared.close()
        if model.opened?.id != i.id { model.reveal(i.id) }
        WindowOpener.main()
    }
}

struct TriageCard: View {
    let item: Item
    /// In the window; the menu bar panel is narrower.
    var big = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(item.kind.title) · \(item.source == .web ? (item.displayURL ?? "Web") : item.source.title)")
                .font(.system(size: 13)).foregroundStyle(Palette.ink3).lineLimit(1)
            Text(item.title)
                .font(.system(size: big ? 22 : 17, weight: .medium)).tracking(big ? -0.33 : 0).lineSpacing(2)
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .direction(of: item.title)
                .padding(.top, 6)
            if !item.why.isEmpty {
                Text(item.why).font(.system(size: big ? 15 : 14)).lineSpacing(3).foregroundStyle(Palette.ink2).lineLimit(4).direction(of: item.why).padding(.top, 10)
            }
            if let unsure = item.unsure {
                Text(unsure).font(.system(size: 13)).foregroundStyle(Palette.ink3).padding(.top, 10)
            }
        }
        .padding(big ? 24 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.block, in: RoundedRectangle(cornerRadius: big ? 24 : 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Every Intent, 4 to a row in the user's order: icon, name, key 1-9, in ink. Sift's suggestion is the filled one.
struct IntentTiles: View {
    let item: Item
    var onPick: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(Array(model.intents.enumerated()), id: \.element.id) { n, intent in
                IntentButton(intent: intent, key: n < 9 ? n + 1 : nil, guessed: intent.id == item.intent) { onPick(intent.id) }
            }
        }
    }
}

struct IntentButton: View {
    let intent: Intent
    let key: Int?
    let guessed: Bool
    var action: () -> Void
    @LocalState private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                IntentGlyph(icon: intent.icon, size: 17).frame(height: 20)
                Text(intent.name).font(.system(size: 14, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8).frame(height: 20)
                Text(key.map(String.init) ?? " ").font(.system(size: 12)).opacity(0.7).frame(height: 17)
            }
            .foregroundStyle(guessed ? Palette.onCommit : Palette.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(guessed ? Palette.commit : Palette.block, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { if hovering { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(guessed ? Palette.onCommit.opacity(0.14) : Palette.ink.opacity(0.05)) } }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressScale())
        .onHover { hovering = $0 }
        .help(intent.name)
        .accessibilityLabel("\(intent.name)\(key.map { ", key \($0)" } ?? "")\(guessed ? ", Sift's guess" : "")")
    }
}
