import AppKit
import CoreGraphics
import Vision

// Only capture a window owned by the app process started for this test.
let pid = Int(CommandLine.arguments[1])!
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let required = Array(CommandLine.arguments.dropFirst(3)).map { $0.lowercased() }
let deadline = Date().addingTimeInterval(150)
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
defer { try? FileManager.default.removeItem(at: scratch) }
repeat {
    guard kill(Int32(pid), 0) == 0 else { break }
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for window in windows where window[kCGWindowOwnerPID as String] as? Int == pid {
        guard let number = window[kCGWindowNumber as String] as? Int else { continue }
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(number), scratch.path]
        try capture.run()
        capture.waitUntilExit()
        guard capture.terminationStatus == 0 else { continue }
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        try VNImageRequestHandler(url: scratch).perform([text])
        let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let joined = lines.joined(separator: " ").lowercased()
        guard required.allSatisfy({ joined.contains($0) }) else { continue }
        try FileManager.default.copyItem(at: scratch, to: output)
        try lines.joined(separator: "\n").write(to: output.deletingPathExtension().appendingPathExtension("txt"), atomically: true, encoding: .utf8)
        exit(0)
    }
    Thread.sleep(forTimeInterval: 2)
} while Date() < deadline
fputs("Expected alert was not observed in the launched app.\n", stderr)
exit(1)
