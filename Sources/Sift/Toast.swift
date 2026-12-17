import AppKit
import SiftCore
import SwiftUI

@MainActor
@Observable
final class ToastState {
    var title = ""
    var itemID = ""
    var shown = false
    var detail = "Sorting in a minute"
    /// Only for an Item this capture made, not for one that was already there.
    var canUndo = false
}

/// "Saved to Sift": a glass toast at the top right, under the menu bar.
@MainActor
final class ToastController {
    static let shared = ToastController()
    private let state = ToastState()
    private lazy var panel: FloatingPanel = {
        let p = FloatingPanel(size: NSSize(width: 380, height: 150))
        p.level = .statusBar
        p.ignoresMouseEvents = false
        p.contentView = NSHostingView(rootView: ToastView(state: state, onTap: { [weak self] in self?.hide() }, onUndo: { [weak self] in self?.undo() },
                                                           onHover: { [weak self] on in on ? self?.hideWork?.cancel() : self?.hideLater() }))
        return p
    }()
    private var hideWork: DispatchWorkItem?

    func show(_ item: Item) {
        state.itemID = item.id
        state.title = item.title
        state.detail = item.status == .new ? "Sorting in a minute" : "Already in Sift"
        state.canUndo = item.status == .new && Date().timeIntervalSince(item.created) < 5
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.maxX - panel.frame.width, y: f.maxY - panel.frame.height))
        panel.orderFrontRegardless()
        state.shown = true
        hideLater()
    }

    /// Stays longer while Undo is offered, and as long as the pointer is on it.
    private func hideLater() {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (state.canUndo ? 6 : 3.5), execute: work)
    }

    /// The fetched title arrives a moment after saving a link.
    func update(_ item: Item) {
        guard item.id == state.itemID else { return }
        withAnimation(.smooth) { state.title = item.title }
    }

    /// Takes the capture back.
    private func undo() {
        if let item = AppModel.shared.library.load(state.itemID) { AppModel.shared.remove(item) }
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
    var onUndo: () -> Void
    var onHover: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Palette.green)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text("Saved to Sift")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.label)
                Text(state.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.body)
                    .lineLimit(2)
                    .contentTransition(.opacity)
                Text(state.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
            if state.canUndo {
                Button("Undo", action: onUndo)
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(4)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 330, alignment: .leading)
        .siftGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), reduceTransparency: reduceTransparency, frosted: true)
        .contentShape(RoundedRectangle(cornerRadius: 20))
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
