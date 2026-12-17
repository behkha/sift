// Lists on-screen windows of an app: id, layer, bounds. Usage: swift scripts/windows.swift Sift
import CoreGraphics
import Foundation
let name = CommandLine.arguments.dropFirst().first ?? "Sift"
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerName as String] as? String) == name {
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    print(w[kCGWindowNumber as String] ?? 0, w[kCGWindowLayer as String] ?? 0, b["X"] ?? 0, b["Y"] ?? 0, b["Width"] ?? 0, b["Height"] ?? 0, w[kCGWindowName as String] ?? "")
}
