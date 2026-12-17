// Drives a running "Sift Dev" (scripts/package.sh debug --dev) without touching an installed Sift:
// the dev build has no sift:// scheme, so this posts the URL to it directly.
// Usage: swift scripts/drive.swift "sift://open?section=try"
import Foundation
guard let url = CommandLine.arguments.dropFirst().first else { print("usage: drive.swift <sift:// URL>"); exit(2) }
DistributedNotificationCenter.default().postNotificationName(.init("com.behkha.sift.dev.open"), object: url,
                                                             userInfo: nil, deliverImmediately: true)
