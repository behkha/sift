import AppKit
import UniformTypeIdentifiers

/// The "Sift" entry in the macOS Share menu. It is sandboxed and cannot write to ~/Sift,
/// so it hands what was shared to the app through `sift://add?url=…&text=…`
/// (which also launches Sift if it is not running), then closes at once.
@objc(ShareViewController)
final class ShareViewController: NSViewController {
    override var nibName: NSNib.Name? { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { await self.handOff() }
    }

    @MainActor
    private func handOff() async {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var url: String?
        var text: String?
        for item in items {
            if text == nil, let s = item.attributedContentText?.string, !s.isEmpty { text = s }
            for provider in item.attachments ?? [] {
                if url == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let v = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) {
                    if let u = v as? URL { url = u.absoluteString }
                    else if let d = v as? Data { url = URL(dataRepresentation: d, relativeTo: nil)?.absoluteString }
                    else if let s = v as? String { url = s }
                }
                if text == nil, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let v = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) {
                    text = (v as? String) ?? (v as? Data).map { String(decoding: $0, as: UTF8.self) }
                }
            }
        }
        var comps = URLComponents()
        comps.scheme = "sift"
        comps.host = "add"
        comps.queryItems = [url.map { URLQueryItem(name: "url", value: $0) },
                            text.map { URLQueryItem(name: "text", value: $0) }].compactMap { $0 }
        if let target = comps.url, url != nil || text != nil {
            NSWorkspace.shared.open(target)
        }
        extensionContext?.completeRequest(returningItems: nil)
    }
}
