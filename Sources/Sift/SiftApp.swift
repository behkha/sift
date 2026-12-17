import AppKit
import Carbon.HIToolbox
import SiftCore
import SwiftUI

@main
struct SiftApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @LocalState private var model = AppModel.shared

    // The menu bar item, Triage panel and main window are AppKit-hosted (see StatusItem.swift, WindowOpener).
    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { WindowOpener.settings() }.keyboardShortcut(",", modifiers: .command)
                }
            }
    }
}

/// The main window: SwiftUI content in an AppKit window Sift fully controls (open from URLs, Dock icon only while open).
@MainActor
final class WindowOpener: NSObject, NSWindowDelegate {
    static let shared = WindowOpener()
    private var window: NSWindow?

    static func main() { shared.show() }

    static func settings() {
        AppModel.shared.section = .settings
        shared.show()
    }

    func show() {
        let w = window ?? make()
        window = w
        NSApp.setActivationPolicy(.regular)
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func make() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Sift"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 1000, height: 620)
        w.contentView = NSHostingView(rootView: MainWindow().environment(AppModel.shared))
        w.delegate = self
        w.center()
        w.setFrameAutosaveName("SiftMain")
        return w
    }

    func windowWillClose(_ notification: Notification) {
        if !UserDefaults.standard.bool(forKey: "showInDock") { NSApp.setActivationPolicy(.accessory) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var captureHotkey: Hotkey?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            StatusItemController.shared.install()
            AppModel.shared.start()
        }
        // `defaults write com.behkha.sift showInDock -bool YES` keeps a Dock icon (also lets UI automation see the app).
        if UserDefaults.standard.bool(forKey: "showInDock") { NSApp.setActivationPolicy(.regular) }
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        captureHotkey = Hotkey(keyCode: kVK_Space, modifiers: optionKey, id: 1) {
            MainActor.assumeIsolated { CaptureController.shared.toggle() }
        }
    }

    /// `sift://add?url=…&text=…` (from the Share extension), `sift://capture`.
    @objc func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let comps = URLComponents(string: s) else { return }
        let q = Dictionary((comps.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        MainActor.assumeIsolated {
            switch comps.host {
            case "add": self.saveShared(url: q["url"], text: q["text"])
            case "capture": CaptureController.shared.show(kind: q["kind"].flatMap(CaptureKind.init(rawValue:)))
            case "triage": StatusItemController.shared.open()
            case "open":
                // sift://open?section=try|read|build|know|reference|triage|problems|ideas|today|settings|<recipe id>, or ?item=<id>
                if let id = q["item"], !id.isEmpty { AppModel.shared.reveal(id) }
                else if let name = q["section"] { AppModel.shared.section = AppModel.shared.section(named: name) ?? .today }
                WindowOpener.main()
            default: break
            }
        }
    }

    /// Services menu: "Save to Sift" (fallback for the Share menu).
    @objc func saveToSift(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let url = pboard.string(forType: .URL) ?? pboard.propertyList(forType: NSPasteboard.PasteboardType("public.url")) as? String
        let text = pboard.string(forType: .string)
        MainActor.assumeIsolated { saveShared(url: url, text: text) }
    }

    @MainActor
    private func saveShared(url: String?, text: String?) {
        let item: Item
        let onUpdate: @Sendable (Item) -> Void = { updated in
            Task { @MainActor in
                ToastController.shared.update(updated)
                AppModel.shared.reload()
            }
        }
        if let url, !url.isEmpty {
            item = Capture.link(url, note: text, onUpdate: onUpdate)
        } else if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            item = Capture.shared(text: text, onUpdate: onUpdate)
        } else { return }
        AppModel.shared.reload()
        ToastController.shared.show(item)
    }
}
