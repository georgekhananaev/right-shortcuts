// Brings an app to the front, so its window shows as active, and prints the number of its
// largest window for screencapture -l.
// Usage: front-window <process id>     (exits with 1 while the process has no window yet)
import AppKit

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("usage: front-window <process id>\n".utf8))
    exit(2)
}
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
let sizes = windows.compactMap { window -> (id: Int, area: Double)? in
    guard window[kCGWindowOwnerPID] as? Int32 == pid, window[kCGWindowLayer] as? Int == 0,
          let id = window[kCGWindowNumber] as? Int,
          let bounds = window[kCGWindowBounds] as? [String: Double],
          let width = bounds["Width"], let height = bounds["Height"], width > 400 else { return nil }
    return (id, width * height)
}
guard let largest = sizes.max(by: { $0.area < $1.area }) else { exit(1) }
NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows])
print(largest.id)
