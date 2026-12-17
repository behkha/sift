import SiftCore
import SwiftUI

/// Today (Main.dc.html, "Three for today"): up to three picks to start, the first as a card with the one filled button,
/// the rest as rows; finished ones stay until midnight with what came of them. Below, the first Brief as the digest.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    var go: (Section) -> Void
    /// The pick whose "What came of it?" field is open after Done.
    @LocalState private var asking: String?

    var body: some View {
        let picks = model.picks
        let open = picks.filter { !model.isFinishedToday($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 22)
                if let first = open.first { card(first) }
                ForEach(open.dropFirst()) { row($0) }
                ForEach(picks.filter(model.isFinishedToday)) { finished($0) }
                digest.padding(.top, 34)
            }
            .frame(width: 700, alignment: .leading)
            .padding(.top, 48)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .overlay(alignment: .bottom) { LibraryComposer(hint: "Ask, or find something you saved", origin: "Today") }
        .contextMenu {
            if !ChatHub.shared.conversation(for: .today).isEmpty {
                Button("Clear Conversation") { ChatHub.shared.conversation(for: .today).clear() }
            }
        }
        .onAppear { model.refreshToday() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                Text(model.today.title(items: model.items))
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.label)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            HStack(spacing: 8) {
                Text("I have").foregroundStyle(Palette.body)
                Menu {
                    ForEach(Today.budgets, id: \.self) { b in
                        Toggle(Today.budgetTitle(b), isOn: Binding(get: { model.today.budget == b }, set: { _ in model.setBudget(b) }))
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(Today.budgetTitle(model.today.budget)).fontWeight(.semibold)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Palette.label)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(Palette.label.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("I have \(Today.budgetTitle(model.today.budget))")
            }
            .font(.system(size: 14))
        }
    }

    // MARK: Picks

    private func line(_ i: Item) -> String { model.today.lines[i.id] ?? i.why }

    private func title(_ i: Item) -> String { i.step.isEmpty ? i.title : i.step }

    /// The first open pick: Start (the one filled button) and Not today; once started, Continue, Done, Not today.
    private func card(_ i: Item) -> some View {
        HStack(alignment: .top, spacing: 18) {
            IntentTile(intent: model.intent(i.intent), size: 44)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    titleButton(i, size: 22, weight: .bold)
                    Spacer(minLength: 8)
                    minutes(i)
                }
                if !line(i).isEmpty {
                    Text(line(i))
                        .font(.serif(16))
                        .lineSpacing(4)
                        .foregroundStyle(Palette.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if i.started == nil {
                        FilledButton(title: "Start", big: true) { begin(i) }
                    } else {
                        FilledButton(title: "Continue", big: true) { begin(i) }
                        QuietButton("Done", big: true) { done(i) }
                    }
                    QuietButton("Not today", big: true) { model.notToday(i) }
                }
                .padding(.top, 9)
            }
        }
        .padding(22)
        .background(Palette.well, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 0.5))
        .accessibilityElement(children: .contain)
        .contextMenu { Button("Not today") { model.notToday(i) } }
    }

    /// The other open picks: tile, title, minutes and a quiet Start.
    private func row(_ i: Item) -> some View {
        HStack(spacing: 18) {
            IntentTile(intent: model.intent(i.intent), size: 28).frame(width: 44)
            titleButton(i, size: 16, weight: .semibold)
            Spacer(minLength: 8)
            minutes(i)
            QuietButton(i.started == nil ? "Start" : "Continue") { begin(i) }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { Hairline() }
        .contextMenu {
            if i.started != nil { Button("Done") { done(i) } }
            Button("Not today") { model.notToday(i) }
        }
    }

    /// Finished today: the check, the title, and what came of it (asked for right after Done).
    private func finished(_ i: Item) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Palette.green)
                .frame(width: 44)
                .accessibilityLabel("Done")
            VStack(alignment: .leading, spacing: 1) {
                Button { open(i) } label: {
                    Text(title(i)).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.secondary).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                OutcomeField(item: i, autofocus: asking == i.id) { asking = nil }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 15)
        .transition(.opacity)
    }

    private func titleButton(_ i: Item, size: CGFloat, weight: Font.Weight) -> some View {
        Button { open(i) } label: {
            Text(title(i))
                .font(.system(size: size, weight: weight))
                .tracking(size > 20 ? -0.3 : 0)
                .foregroundStyle(Palette.label)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .help(i.title)
        .accessibilityHint("Opens the Item")
    }

    @ViewBuilder
    private func minutes(_ i: Item) -> some View {
        if let m = i.minutes {
            Text(IntentPageRow.minutes(m)).font(.system(size: 13)).foregroundStyle(Palette.secondary).monospacedDigit().fixedSize()
        }
    }

    private func open(_ i: Item) { model.reveal(i.id) }

    private func begin(_ i: Item) {
        model.startItem(i)
        model.reveal(i.id)
    }

    private func done(_ i: Item) {
        withAnimation(Motion.smooth(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
            model.finish(i)
            asking = i.id
        }
    }

    // MARK: The first Brief

    @ViewBuilder
    private var digest: some View {
        if let r = model.recipes.first {
            let b = model.latest(r.id)
            Button { go(.brief(r.id)) } label: {
                Label(r.name, systemImage: "sparkle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.brief)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let sec = b?.sections.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sec.title)
                        .font(.serif(20, weight: .semibold))
                        .foregroundStyle(Palette.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(markdown: sec.body)
                        .font(.serif(15))
                        .lineSpacing(4)
                        .foregroundStyle(Palette.body)
                        .frame(maxWidth: 600, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.top, 6)
            }
        }
    }
}

/// What came of a finished Item: one line, editable in place; ↩ saves, empty is fine (Today and the Done page).
struct OutcomeField: View {
    @Environment(AppModel.self) private var model
    let item: Item
    var autofocus = false
    var onCommit: () -> Void = {}
    @LocalState private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text("What came of it?").foregroundStyle(Palette.secondary))
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(Palette.body)
            .focused($focused)
            .onSubmit { commit() }
            .onChange(of: focused) { if !focused { commit() } }
            .onAppear {
                text = item.outcome ?? ""
                if autofocus { DispatchQueue.main.async { focused = true } }
            }
            .onChange(of: item.outcome) { if !focused { text = item.outcome ?? "" } }
            .accessibilityLabel("What came of it?")
    }

    private func commit() {
        model.setOutcome(item, text)
        focused = false
        onCommit()
    }
}
