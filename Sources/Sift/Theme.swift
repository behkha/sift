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

    static func tint(_ intent: Intent) -> Color {
        switch intent {
        case .read: Color(light: 0x0A84FF, dark: 0x0A84FF)
        case .try: Color(light: 0xFF9500, dark: 0xFF9F0A)
        case .build: Color(light: 0xAF52DE, dark: 0xBF5AF2)
        case .know: Color(light: 0x8E8E93, dark: 0x8E8E93)
        case .reference: Color(light: 0x30B0C7, dark: 0x40C8E0)
        }
    }

    /// Readable text colour for an Intent label on a light card (orange needs darkening).
    static func text(_ intent: Intent) -> Color {
        switch intent {
        case .try: tryText
        case .know: secondary
        default: tint(intent)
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
