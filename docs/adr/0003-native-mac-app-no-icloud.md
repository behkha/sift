# A native Mac app is the capture point, not iCloud

The author rejected iCloud as the path from share to inbox and chose a native macOS app (SwiftUI, Liquid Glass) with a Share extension, menu bar extra and main window. The app writes Items as plain markdown files (ADR 0002), so Claude Code still reads the library with no setup. Telegram was dropped from v1.

## Considered Options
An Apple Shortcut writing to an iCloud Drive folder: free and needed no app, rejected by the author.

Later (round 5): with iCloud ruled out there is no path from an iPhone, so the iPhone is out of scope, and the app is built with SwiftPM and Command Line Tools only (no Xcode).
