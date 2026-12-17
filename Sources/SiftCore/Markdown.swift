import Foundation

/// Claude's answers as blocks (paragraph, heading, list, quote, code), so each can be laid out on its own and only the
/// last one is parsed again while an answer streams in.
public enum MarkdownBlock: Hashable, Sendable {
    case paragraph(String)
    case heading(Int, String)
    /// Items, and whether the list is numbered.
    case list([String], ordered: Bool)
    case quote(String)
    case code(String)

    public var text: String {
        switch self {
        case .paragraph(let s), .heading(_, let s), .quote(let s), .code(let s): s
        case .list(let items, _): items.joined(separator: "\n")
        }
    }

    public static func parse(_ text: String) -> [MarkdownBlock] {
        var out: [MarkdownBlock] = []
        var para: [String] = [], items: [String] = [], quote: [String] = [], code: [String]? = nil
        var ordered = false
        func flush() {
            if !para.isEmpty { out.append(.paragraph(para.joined(separator: "\n"))); para = [] }
            if !items.isEmpty { out.append(.list(items, ordered: ordered)); items = [] }
            if !quote.isEmpty { out.append(.quote(quote.joined(separator: "\n"))); quote = [] }
        }
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if var c = code {
                if line.hasPrefix("```") { out.append(.code(c.joined(separator: "\n"))); code = nil } else { c.append(raw); code = c }
                continue
            }
            if line.hasPrefix("```") { flush(); code = []; continue }
            if line.isEmpty { flush(); continue }
            if let m = line.firstMatch(of: #/^(#{1,4})\s+(.*)$/#) { flush(); out.append(.heading(m.1.count, String(m.2))); continue }
            if line.hasPrefix(">") {
                if !para.isEmpty || !items.isEmpty { flush() }
                quote.append(String(line.dropFirst()).trimmingCharacters(in: .whitespaces)); continue
            }
            if let m = line.firstMatch(of: #/^(?:[-*•]|(\d+)[.)])\s+(.*)$/#) {
                if !para.isEmpty || !quote.isEmpty { flush() }
                if items.isEmpty { ordered = m.1 != nil }
                items.append(String(m.2)); continue
            }
            if !items.isEmpty, raw.hasPrefix("  ") { items[items.count - 1] += " " + line; continue }
            if !items.isEmpty || !quote.isEmpty { flush() }
            para.append(line)
        }
        if let c = code { out.append(.code(c.joined(separator: "\n"))) }
        flush()
        return out
    }
}

public extension String {
    /// The first letter with a direction decides: Persian, Arabic and Hebrew read right to left.
    var startsRightToLeft: Bool {
        for u in unicodeScalars where CharacterSet.letters.contains(u) {
            switch u.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF: return true
            default: return false
            }
        }
        return false
    }
}
