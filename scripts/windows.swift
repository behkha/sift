// Lists on-screen windows of an app: id, layer, bounds. Usage: swift scripts/windows.swift "Sift Dev" [pid]
// The pid filter tells two copies apart (an installed Sift and the dev build share a process name).
import CoreGraphics
import Foundation
let name = CommandLine.arguments.dropFirst().first ?? "Sift"
let pid = CommandLine.arguments.dropFirst(2).first.flatMap { Int32($0) }
// All windows, not only on-screen ones: a window on another Space can still be captured by id.
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerName as String] as? String) == name {
    if let pid, (w[kCGWindowOwnerPID as String] as? Int32) != pid { continue }
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    // Skip menu bar slivers; keep windows and the Triage panel.
    if ((b["Height"] as? Double) ?? 0) < 100 { continue }
    print(w[kCGWindowNumber as String] ?? 0, w[kCGWindowLayer as String] ?? 0, b["X"] ?? 0, b["Y"] ?? 0, b["Width"] ?? 0, b["Height"] ?? 0, w[kCGWindowName as String] ?? "")
}
