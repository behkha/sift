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

/// Colours by role, light and dark (retest CONTRACT §6). Tone parts surfaces, ink commits, ember means heat and nothing else.
enum Palette {
    /// The page.
    static let ground = Color(light: 0xF3F3F1, dark: 0x0B0B0C)
    /// What lies on it: lists, cards, fields.
    static let block = Color(light: 0xFFFFFF, dark: 0x17181A)
    /// A quiet control or field on a block.
    static let inset = Color(light: 0xE9E9E6, dark: 0x242528)
    static let ink = Color(light: 0x141413, dark: 0xFFFFFF)
    static let ink2 = Color(light: 0x555553, dark: 0xB6B6B9)
    static let ink3 = Color(light: 0x686865, dark: 0x97979B)
    static let hairline = Color(light: 0x141413, dark: 0xFFFFFF).opacity(0.09)
    /// Rings of earlier tries, dashed edges: 3:1, never text.
    static let quiet = Color(light: 0x868682, dark: 0x77777C)
    /// The one filled button of a view, the chosen chip, the suggestion.
    static let commit = Color(light: 0x141413, dark: 0xFFFFFF)
    static let onCommit = Color(light: 0xFFFFFF, dark: 0x0B0B0C)
    /// The heat of a no, and what it cools to (`Heat`). Never a button, link, count or error.
    static let ember = Color(light: 0xFF5A1F, dark: 0xFF6A33)
    static let ash = Color(light: 0xC9C9C4, dark: 0x3E3F44)
    /// Then and Now: in the dark the newer one is the lighter one too.
    static let then = Color(light: 0xE9E9E6, dark: 0x17181A)
    static let now = Color(light: 0xFFFFFF, dark: 0x242528)

    /// The composer and what floats with it.
    static let float = Color(light: 0xFFFFFF, dark: 0x242528)
    static let onFloat = Color(light: 0xE9E9E6, dark: 0x17181A)
    /// The chosen row of the sidebar, on its glass.
    static let sideRow = Color(light: 0xFFFFFF, dark: 0x2A2B2E)

    /// An Intent's colour (Apple's system colours; the mockups' tile fills).
    static func tint(_ c: IntentColor) -> Color {
        let (l, d) = hex(c)
        return Color(light: l, dark: d)
    }

    static func tint(_ intent: Intent?) -> Color { intent.map { tint($0.color) } ?? ink3 }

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
        let white = 1.05 / (f + 0.05), dark = (f + 0.05) / (lum(0x141413) + 0.05)
        return white >= enough || white >= dark ? 0xFFFFFF : 0x141413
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
    func siftGlass<S: Shape>(in shape: S, reduceTransparency: Bool, frosted: Bool = false, wash: Double = 0.86, color: Color = Palette.block) -> some View {
        if reduceTransparency {
            background(color, in: shape)
                .overlay(shape.stroke(Palette.hairline, lineWidth: 1))
        } else if frosted {
            // Readable over any window: a wash, plus a hairline edge so the panel never melts into white.
            background(color.opacity(wash), in: shape)
                .glassEffect(.regular, in: shape)
                .overlay(shape.stroke(Palette.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 20, y: 12)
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

extension String {
    /// A title inside a sentence of the app: kept apart, so a Persian one does not turn the words around it.
    var isolated: String { "\u{2068}\(self)\u{2069}" }
}
