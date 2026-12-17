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

    /// The main window, made if needed (the dev driver sizes it).
    var mainWindow: NSWindow {
        let w = window ?? make()
        window = w
        return w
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
        if Bundle.main.bundleIdentifier == "com.behkha.sift.dev", ProcessInfo.processInfo.environment["SIFT_LIBRARY"] == nil {
            // Opened from Finder or Spotlight, a test build would change the real library.
            let a = NSAlert()
            a.messageText = "Sift Dev is a test build"
            a.informativeText = "It opens only on a sample library (SIFT_LIBRARY). Open Sift instead."
            NSApp.activate()
            a.runModal()
            exit(0)
        }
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
        listenForDriver()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        // The dev build runs beside an installed Sift, which owns ⌥Space.
        guard Bundle.main.bundleIdentifier != "com.behkha.sift.dev" else { return }
        captureHotkey = Hotkey(keyCode: kVK_Space, modifiers: optionKey, id: 1) {
            MainActor.assumeIsolated { CaptureController.shared.toggle() }
        }
    }

    /// Every chat process ends with the app (ADR 0007).
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { ChatHub.shared.stopAll() }
    }

    /// `sift://add?url=…&text=…` (from the Share extension), `sift://capture`.
    @objc func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue else { return }
        MainActor.assumeIsolated { open(s) }
    }

    /// The dev build (`scripts/package.sh debug --dev`) has no URL scheme, so it runs beside an installed Sift;
    /// `scripts/drive.swift` sends it the same URLs this way.
    private func listenForDriver() {
        guard Bundle.main.bundleIdentifier == "com.behkha.sift.dev" else { return }
        DistributedNotificationCenter.default().addObserver(forName: .init("com.behkha.sift.dev.open"), object: nil, queue: .main) { [weak self] n in
            guard let s = n.object as? String else { return }
            MainActor.assumeIsolated { self?.open(s) }
        }
    }

    @MainActor
    private func open(_ s: String) {
        guard let comps = URLComponents(string: s) else { return }
        let q = Dictionary((comps.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        switch comps.host {
            case "debug" where Bundle.main.bundleIdentifier == "com.behkha.sift.dev": DevDriver.run(q)
            case "add": self.saveShared(url: q["url"], text: q["text"])
            case "capture": CaptureController.shared.show(kind: q["kind"].flatMap(CaptureKind.init(rawValue:)))
            case "triage": StatusItemController.shared.open()
            case "open":
                // sift://open?section=try|read|build|know|reference|triage|problems|ideas|today|settings|<recipe id>, or ?item=<id>
                if let id = q["item"], !id.isEmpty { AppModel.shared.reveal(id) }
                else if let name = q["section"] {
                    AppModel.shared.libraryChat = nil
                    AppModel.shared.openedBrief = nil
                    let section = AppModel.shared.section(named: name) ?? .today
                    // The list itself, as a click in the sidebar does, not the Item last open in it.
                    AppModel.shared.selection[section] = nil
                    AppModel.shared.section = section
                }
                WindowOpener.main()
            default: break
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
