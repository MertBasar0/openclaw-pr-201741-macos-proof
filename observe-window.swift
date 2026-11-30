import CoreGraphics
import Darwin
import Foundation

// Observe only the window metadata for the application started on this runner.
let pid = Int(CommandLine.arguments[1])!
let deadline = Date().addingTimeInterval(100)
repeat {
    guard kill(Int32(pid), 0) == 0 else { break }
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for window in windows where window[kCGWindowOwnerPID as String] as? Int == pid {
        guard let bounds = window[kCGWindowBounds as String] as? [String: Double],
              let width = bounds["Width"], let height = bounds["Height"],
              width >= 150, height >= 75 else { continue }
        print("On-screen window owned by launched app: \(Int(width)) x \(Int(height)); WindowServer sharing state: \(window[kCGWindowSharingState as String] ?? "unavailable").")
        exit(0)
    }
    Thread.sleep(forTimeInterval: 1)
} while Date() < deadline
exit(1)
