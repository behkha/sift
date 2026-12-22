import AppKit
import SiftCore
import SwiftUI

@MainActor
@Observable
final class ToastState {
    var head = ""
    var title = ""
    var itemID = ""
    var shown = false
    /// Undo for an Item this capture made; Try again for a no that was saved once more.
    var action: Action?
    /// It was there already: a click opens it.
    var opens = false

    enum Action: String { case undo = "Undo", again = "Try again" }
}

/// What a capture did: a glass toast at the top right, under the menu bar. Saving again what already has an answer says
/// so instead of making a copy (CONTRACT §1).
@MainActor
final class ToastController {
    static let shared = ToastController()
    private let state = ToastState()
    private lazy var panel: FloatingPanel = {
        let p = FloatingPanel(size: NSSize(width: 390, height: 150))
        p.level = .statusBar
        p.ignoresMouseEvents = false
        p.contentView = NSHostingView(rootView: ToastView(state: state, onTap: { [weak self] in self?.tap() }, onAction: { [weak self] in self?.act() },
                                                           onHover: { [weak self] on in on ? self?.hideWork?.cancel() : self?.hideLater() }))
        return p
    }()
    private var hideWork: DispatchWorkItem?

    func show(_ item: Item) {
        let isNew = Date().timeIntervalSince(item.created) < 5
        state.itemID = item.id
        state.title = item.title
        state.opens = !isNew
        state.action = isNew ? .undo : item.state == .no ? .again : nil
        state.head = switch item.state {
        case .no: isNew ? "Ruled out" : item.ruledOutOn.map { "Ruled out in \($0.title)" } ?? "Ruled out"
        case .never: "Never"
        case .works: "Works since \((item.doneAt ?? item.created).longDay)"
        default: isNew ? "Saved" : "Saved already"
        }
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.maxX - panel.frame.width, y: f.maxY - panel.frame.height))
        panel.orderFrontRegardless()
        state.shown = true
        hideLater()
    }

    /// Stays longer while it offers something, and as long as the pointer is on it.
    private func hideLater() {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (state.action != nil ? 6 : 3.5), execute: work)
    }

    /// The fetched title arrives a moment after saving a link.
    func update(_ item: Item) {
        guard item.id == state.itemID else { return }
        withAnimation(.smooth) { state.title = item.title }
    }

    private func tap() {
        if state.opens { AppModel.shared.reveal(state.itemID); WindowOpener.main() }
        hide()
    }

    private func act() {
        if let item = AppModel.shared.library.load(state.itemID) {
            switch state.action {
            // Takes the capture back.
            case .undo?: AppModel.shared.remove(item)
            case .again?: AppModel.shared.startItem(item); WindowOpener.main()
            case nil: break
            }
        }
        hide()
    }

    func hide() {
        state.shown = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [panel, state] in
            if !state.shown { panel.orderOut(nil) }
        }
    }
}

struct ToastView: View {
    @Bindable var state: ToastState
    var onTap: () -> Void
    var onAction: () -> Void
    var onHover: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.head).font(.system(size: 13)).foregroundStyle(Palette.ink2)
                Text(state.title).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink).lineLimit(2).contentTransition(.opacity).direction(of: state.title)
            }
            Spacer(minLength: 0)
            if let a = state.action { Pill(a.rawValue, .float, small: true, action: onAction) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(width: 340, alignment: .leading)
        .siftGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), reduceTransparency: reduceTransparency, frosted: true, color: Palette.inset)
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .onTapGesture(perform: onTap)
        .onHover(perform: onHover)
        .offset(x: state.shown || reduceMotion ? 0 : 40)
        .opacity(state.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.35), value: state.shown)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}
