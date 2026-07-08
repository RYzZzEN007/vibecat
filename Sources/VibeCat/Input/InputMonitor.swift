import AppKit
import ApplicationServices

/// Watches the mouse and the *rate* of typing so the character can react.
///
/// PRIVACY: the keyboard monitor counts keystrokes per second and nothing
/// else. Key codes, characters, and modifiers are never read, inspected,
/// logged, or stored — the handler only increments an integer (O(1)).
/// Mouse position is polled at low frequency, never captured as a stream.
final class InputMonitor {
    /// Screen-coordinate cursor position, ~10 Hz. Nil while suspended.
    var onMouseSample: ((NSPoint) -> Void)?
    /// Smoothed keystrokes/second, published ~1 Hz while typing occurs.
    var onTypingRate: ((Double) -> Void)?
    /// Fired when a rapid typing burst is detected (comic overheat).
    var onTypingBurst: (() -> Void)?
    /// Fast repeated mouse movement near a point of interest (cursor hunt).
    /// The engine decides what "near the cat" means via `huntRegionProvider`.
    var onCursorHunt: (() -> Void)?
    var huntRegionProvider: (() -> CGRect?)?

    private(set) var accessibilityGranted = false
    /// Timestamp of the most recent user input (mouse motion or keypress).
    private(set) var lastActivityAt = Date.timeIntervalSinceReferenceDate

    private var mouseTimer: Timer?
    private var keyMonitor: Any?
    private var suspended = true

    // Typing rate tracking — just counters and timestamps.
    private var keyCount = 0
    private var rateWindowStart = Date.timeIntervalSinceReferenceDate
    private var smoothedRate: Double = 0
    private var lastBurstAt: TimeInterval = 0

    // Cursor-hunt tracking.
    private var lastMouse = NSPoint.zero
    private var fastMovesNearCat = 0
    private var lastFastMoveAt: TimeInterval = 0
    private var lastHuntAt: TimeInterval = 0

    // MARK: - Lifecycle

    /// `promptForPermission`: shows the system Accessibility prompt once if
    /// not yet trusted. Typing-rate features silently disable when denied.
    func start(promptForPermission: Bool) {
        accessibilityGranted = AXIsProcessTrusted()
        if !accessibilityGranted, promptForPermission {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            accessibilityGranted = AXIsProcessTrustedWithOptions(options)
            if !accessibilityGranted {
                Log.info("Accessibility not granted — typing reactions disabled until approved (System Settings → Privacy & Security → Accessibility)")
            }
        }
        installKeyMonitorIfPossible()
        resume()
    }

    /// All polling stops while the character sleeps (CPU budget).
    func suspend() {
        guard !suspended else { return }
        suspended = true
        mouseTimer?.invalidate()
        mouseTimer = nil
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.sampleMouse()
        }
        timer.tolerance = 0.03
        mouseTimer = timer
    }

    deinit {
        mouseTimer?.invalidate()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    // MARK: - Keyboard rate (never key identity)

    private func installKeyMonitorIfPossible() {
        guard keyMonitor == nil, accessibilityGranted else { return }
        // O(1) handler: increments a counter. The event's contents are
        // deliberately never touched (see privacy note above).
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
            self?.keyCount += 1
            self?.lastActivityAt = Date.timeIntervalSinceReferenceDate
        }
    }

    /// Piggybacks on the mouse timer tick (10 Hz) to publish typing rate.
    private func publishTypingRateIfDue(now: TimeInterval) {
        let elapsed = now - rateWindowStart
        guard elapsed >= 1.0 else { return }
        let instantRate = Double(keyCount) / elapsed
        keyCount = 0
        rateWindowStart = now

        // Fast attack, slow release — kneading starts promptly, winds down.
        let alpha = instantRate > smoothedRate ? 0.5 : 0.2
        smoothedRate += (instantRate - smoothedRate) * alpha
        onTypingRate?(smoothedRate)

        if instantRate >= 8, now - lastBurstAt > 30 {
            lastBurstAt = now
            onTypingBurst?()
        }
    }

    // MARK: - Mouse

    private func sampleMouse() {
        let now = Date.timeIntervalSinceReferenceDate
        let location = NSEvent.mouseLocation
        if hypot(location.x - lastMouse.x, location.y - lastMouse.y) > 4 {
            lastActivityAt = now
        }
        onMouseSample?(location)
        publishTypingRateIfDue(now: now)

        // Cursor hunt: several fast strokes near the character in a short
        // window. Rate-limited hard so it stays a rare treat.
        defer { lastMouse = location }
        guard let region = huntRegionProvider?() else { return }
        let speed = hypot(location.x - lastMouse.x, location.y - lastMouse.y)   // pt per 100ms
        let nearCat = region.insetBy(dx: -120, dy: -120).contains(location)
        if speed > 90, nearCat {
            if now - lastFastMoveAt > 1.2 {
                fastMovesNearCat = 0
            }
            lastFastMoveAt = now
            fastMovesNearCat += 1
            if fastMovesNearCat >= 4, now - lastHuntAt > 75 {
                lastHuntAt = now
                fastMovesNearCat = 0
                onCursorHunt?()
            }
        }
    }
}
