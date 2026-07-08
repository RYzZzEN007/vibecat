import AppKit

/// Detects whether the frontmost app has a window covering an entire screen
/// (video/fullscreen contexts) so the cat can slide into peek mode.
///
/// Uses CGWindowList bounds/PID/layer only — no window names or contents,
/// which keeps this outside any screen-recording permission. Polled gently.
final class FullscreenDetector {
    var onChange: ((Bool) -> Void)?
    private(set) var isFullscreen = false
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = 1.0
        self.timer = timer
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if isFullscreen {
            isFullscreen = false
            onChange?(false)
        }
    }

    private func poll() {
        let detected = Self.frontmostAppIsFullscreen()
        if detected != isFullscreen {
            isFullscreen = detected
            onChange?(detected)
        }
    }

    private static func frontmostAppIsFullscreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier,
              front.bundleIdentifier != "com.apple.finder" else { return false }
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let pid = front.processIdentifier
        let screens = NSScreen.screens.map(\.frame)

        for info in windows {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            let width = boundsDict["Width"] ?? 0
            let height = boundsDict["Height"] ?? 0
            for screen in screens where abs(width - screen.width) < 2 && abs(height - screen.height) < 2 {
                return true
            }
        }
        return false
    }
}
