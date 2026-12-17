import AppKit

/// Sift's mark for the menu bar: grains above a sieve, one through it. Same geometry as the small app icon
/// sizes in `scripts/make-icon.swift` (1024 grid).
enum Grain {
    static let menuBar: NSImage = {
        let side: CGFloat = 18
        let img = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            // The mark fills 170...854 of the grid.
            let k = side / 684
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
                NSRect(x: (x - 170) * k, y: (y - 176) * k, width: w * k, height: h * k)
            }
            NSColor.black.setFill()
            for (x, y, rad) in [(340, 300, 62), (540, 270, 62), (700, 350, 62), (590, 720, 84)] as [(CGFloat, CGFloat, CGFloat)] {
                NSBezierPath(ovalIn: r(x - rad, y - rad, rad * 2, rad * 2)).fill()
            }
            for (x, w) in [(200, 270), (710, 114)] as [(CGFloat, CGFloat)] {
                NSBezierPath(roundedRect: r(x, 470, w, 84), xRadius: 42 * k, yRadius: 42 * k).fill()
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Sift"
        return img
    }()
}
