import AppKit
import SiftCore
import SwiftUI

extension Color {
    /// A colour with separate light and dark values (dark follows Apple's dark palette).
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Colours from the approved mockups (light) and Apple's dark palette (dark).
enum Palette {
    static let label = Color(light: 0x1D1D1F, dark: 0xF5F5F7)
    static let body = Color(light: 0x3A3A3C, dark: 0xD1D1D6)
    static let secondary = Color(light: 0x6E6E73, dark: 0x98989D)
    static let content = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let list = Color(light: 0xFBFBFD, dark: 0x232325)
    static let window = Color(light: 0xEFF0F4, dark: 0x161617)
    static let well = Color(light: 0xF5F5F7, dark: 0x2C2C2E)
    static let card = Color(light: 0xFFFFFF, dark: 0x2C2C2E)
    static let hairline = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.1)
    static let accent = Color(light: 0x0A84FF, dark: 0x0A84FF)
    /// Filled buttons and the selected row (the mockups' #0A6FE0): white text on it passes 4.5:1, on `accent` it does not.
    static let accentFill = Color(light: 0x0A6FE0, dark: 0x0A6FE0)
    static let brief = Color(light: 0x5E5CE6, dark: 0x7D7AFF)
    static let green = Color(light: 0x34C759, dark: 0x30D158)
    static let problem = Color(light: 0xFF3B30, dark: 0xFF453A)
    static let idea = Color(light: 0xFFCC00, dark: 0xFFD60A)
    static let tryText = Color(light: 0xC46A00, dark: 0xFF9F0A)
    /// Warnings in small text: tryText is too light on the frosted wash (3:1).
    static let warning = Color(light: 0x9A4F00, dark: 0xFF9F0A)
    /// Wash for floating glass panels.
    static let frost = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.12, alpha: 0.72) : NSColor(white: 0.97, alpha: 0.78)
    })

    /// An Intent's colour (Apple's system colours; the mockups' tile fills).
    static func tint(_ c: IntentColor) -> Color {
        let (l, d) = hex(c)
        return Color(light: l, dark: d)
    }

    static func tint(_ intent: Intent?) -> Color { intent.map { tint($0.color) } ?? secondary }

    /// Light and dark values of each Intent colour.
    static func hex(_ c: IntentColor) -> (UInt32, UInt32) {
        switch c {
        case .red: (0xFF3B30, 0xFF453A)
        case .orange: (0xFF9500, 0xFF9F0A)
        case .yellow: (0xF5B800, 0xF5B800)
        case .green: (0x34C759, 0x30D158)
        case .mint: (0x00C7BE, 0x00C7BE)
        case .teal: (0x30B0C7, 0x40C8E0)
        case .blue: (0x0A84FF, 0x0A84FF)
        case .indigo: (0x5856D6, 0x5E5CE6)
        case .purple: (0xAF52DE, 0xBF5AF2)
        case .pink: (0xFF2D55, 0xFF375F)
        case .brown: (0xA2845E, 0xAC8E68)
        case .gray: (0x8E8E93, 0x8E8E93)
        }
    }

    /// A glyph or large text on a surface painted in this colour: white, as approved, unless it falls under 3:1
    /// (yellow, orange, green, mint, teal); then near-black (CONTRACT §4).
    static func ink(on c: IntentColor) -> Color {
        let (l, d) = hex(c)
        return Color(light: inkHex(l, white: 3), dark: inkHex(d, white: 3))
    }

    /// Small text on it: whichever of the two has more contrast.
    static func smallInk(on c: IntentColor) -> Color {
        let (l, d) = hex(c)
        return Color(light: inkHex(l), dark: inkHex(d))
    }

    /// White when it reaches `white`, else the one with more contrast.
    static func inkHex(_ fill: UInt32, white enough: Double = .infinity) -> UInt32 {
        func lum(_ v: UInt32) -> Double {
            func ch(_ x: UInt32) -> Double {
                let c = Double(x) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * ch((v >> 16) & 0xFF) + 0.7152 * ch((v >> 8) & 0xFF) + 0.0722 * ch(v & 0xFF)
        }
        let f = lum(fill)
        let white = 1.05 / (f + 0.05), dark = (f + 0.05) / (lum(0x1D1D1F) + 0.05)
        return white >= enough || white >= dark ? 0xFFFFFF : 0x1D1D1F
    }

    /// Readable text in an Intent's colour on a plain page (orange and yellow need darkening in light mode).
    static func text(_ intent: Intent?) -> Color {
        guard let c = intent?.color else { return secondary }
        switch c {
        case .orange: return tryText
        case .yellow: return Color(light: 0x8A6A00, dark: 0xF5B800)
        case .gray: return secondary
        case .mint, .teal: return Color(light: 0x00777A, dark: 0x40C8E0)
        case .green: return Color(light: 0x1E7B34, dark: 0x30D158)
        default: return tint(c)
        }
    }
}

enum Motion {
    /// Default spring, or no motion when Reduce Motion is on.
    static func smooth(_ reduce: Bool) -> Animation? { reduce ? nil : .smooth }
    static func snappy(_ reduce: Bool) -> Animation? { reduce ? nil : .snappy }
}

extension Font {
    /// New York, Apple's serif.
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension View {
    /// Liquid Glass, or a solid material when Reduce Transparency is on.
    /// `frosted` adds a light wash so text stays readable over busy windows (capture panel, toast).
    @ViewBuilder
    func siftGlass<S: Shape>(in shape: S, reduceTransparency: Bool, frosted: Bool = false, wash: Double = 0.86) -> some View {
        if reduceTransparency {
            background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.stroke(Palette.hairline, lineWidth: 0.5))
        } else if frosted {
            // Readable over any window: a wash, plus a hairline edge so the panel never melts into white.
            background(Palette.content.opacity(wash), in: shape)
                .glassEffect(.regular, in: shape)
                .overlay(shape.stroke(Color.black.opacity(0.14), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.28), radius: 22, y: 14)
        } else {
            glassEffect(.regular, in: shape)
        }
    }
}

/// SwiftUI's `@State` is a macro on the 27 SDK and its plugin ships only with Xcode.
/// Building with Command Line Tools, use the property wrapper through this alias: `@LocalState var x = 0`.
typealias LocalState<T> = SwiftUI.State<T>

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Text {
    /// AI-written text (Briefs, Stories) is markdown: bold, italics, `code`, links. Plain text if it fails to parse.
    init(markdown: String) {
        let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let a = try? AttributedString(markdown: markdown, options: opts) { self.init(a) } else { self.init(verbatim: markdown) }
    }
}

/// A one-pixel rule in the hairline colour, whatever the screen's scale.
struct Hairline: View {
    @Environment(\.displayScale) private var scale
    var body: some View { Rectangle().fill(Palette.hairline).frame(height: 1 / max(scale, 1)) }
}

extension View {
    /// Lays text out right to left when it starts in a right-to-left script (Persian), filling the width so it hugs
    /// the right edge (CONTRACT §6).
    func direction(of text: String) -> some View {
        let rtl = text.startsRightToLeft
        return multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }
}
