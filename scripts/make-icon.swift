// Draws the Sift app icon (the "Grain" mark) and writes Packaging/AppIcon.icns. Needs only Command Line Tools.
// Usage: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appending(path: "Sift-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(_ px: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // 1024 grid with y down; Apple's template: an 824 pt shape with a 100 pt margin.
    c.translateBy(x: 0, y: CGFloat(px))
    c.scaleBy(x: CGFloat(px) / 1024, y: -CGFloat(px) / 1024)
    let shape = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 22 * CGFloat(px) / 1024, color: CGColor(gray: 0, alpha: 0.28))
    c.addPath(shape); c.setFillColor(color(0xF2F4F8)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(0xFFFFFF), color(0xE4E7EE)] as CFArray, locations: nil)!,
                         start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    c.restoreGState()
    // Small sizes use the simpler mark of the menu bar, so the grains stay apart.
    let small = px <= 32
    c.setFillColor(color(0x2B3342))
    let grains: [(CGFloat, CGFloat)] = small ? [(340, 300), (540, 270), (700, 350)] : [(400, 236), (548, 266), (318, 368), (466, 392), (656, 372)]
    let r: CGFloat = small ? 62 : 50
    for (x, y) in grains { c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
    let bars: [(CGFloat, CGFloat)] = small ? [(200, 270), (710, 114)] : [(218, 150), (426, 114), (704, 102)]
    let (y, h): (CGFloat, CGFloat) = small ? (470, 84) : (500, 64)
    for (x, w) in bars {
        c.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)); c.fillPath()
    }
    c.setFillColor(color(0xFF8A00))
    let (gx, gy, gr): (CGFloat, CGFloat, CGFloat) = small ? (590, 720, 84) : (622, 704, 76)
    c.fillEllipse(in: CGRect(x: gx - gr, y: gy - gr, width: 2 * gr, height: 2 * gr))
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

for pt in [16, 32, 128, 256, 512] {
    try draw(pt).write(to: set.appending(path: "icon_\(pt)x\(pt).png"))
    try draw(pt * 2).write(to: set.appending(path: "icon_\(pt)x\(pt)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", "-o", root.appending(path: "Packaging/AppIcon.icns").path, set.path]
try p.run()
p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
print(p.terminationStatus == 0 ? "wrote Packaging/AppIcon.icns" : "iconutil failed")
exit(p.terminationStatus)
