import AppKit
import SpriteKit

/// Borderless, transparent, always-on-top window that hosts the character's
/// SpriteKit scene. Manages click-through so only the character's bounds
/// accept mouse input: a global+local mouse-moved monitor flips
/// `ignoresMouseEvents` as the pointer enters/leaves the character.
final class OverlayWindowController {
    static let windowSize = CGSize(width: 220, height: 220)
    private static let screenMargin: CGFloat = 24

    let window: NSWindow
    private let skView: InteractiveSKView

    /// Petting callbacks (hover/click), wired to the engine.
    var petHandler: ((PetGesture) -> Void)?
    /// The user finished dragging the character (Phase 5 adds persistence).
    var dragEndedHandler: (() -> Void)?
    /// Live drag velocity in pt/s for mochi stretch (zero on release).
    var dragVelocityHandler: ((CGVector) -> Void)?
    private var lastDragTime: TimeInterval = 0

    /// Character's interactive bounds in screen coordinates.
    var characterScreenRect: CGRect {
        CGRect(x: window.frame.origin.x + sceneHitRect.origin.x,
               y: window.frame.origin.y + sceneHitRect.origin.y,
               width: sceneHitRect.width,
               height: sceneHitRect.height)
    }

    /// Character interactive bounds in scene coordinates.
    private var sceneHitRect: CGRect = .zero
    private var pointerInside = false
    private var eventMonitors: [Any] = []
    private var dragStartLocation: NSPoint?
    private var didDrag = false

    init(scene: SKScene) {
        let size = Self.windowSize
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.ignoresMouseEvents = true

        skView = InteractiveSKView(frame: CGRect(origin: .zero, size: size))
        skView.allowsTransparency = true
        skView.preferredFramesPerSecond = 30
        skView.ignoresSiblingOrder = false
        window.contentView = skView
        skView.presentScene(scene)
    }

    deinit {
        eventMonitors.forEach(NSEvent.removeMonitor)
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
    }

    /// Restores the saved per-display position when one exists, otherwise
    /// falls back to the bottom-right corner.
    weak var preferences: Preferences?

    func show() {
        if let restored = savedPosition() {
            window.setFrameOrigin(restored)
        } else {
            positionBottomRight()
        }
        window.orderFrontRegardless()
    }

    private var hiddenByUser = false
    private var occluded = false
    private var occlusionObserver: Any?

    func setVisible(_ visible: Bool) {
        hiddenByUser = !visible
        if visible {
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
        updatePauseState()
    }

    /// Stop rendering entirely while nothing of the window is visible
    /// (hidden by the user, covered, or on a sleeping display).
    func startOcclusionTracking() {
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.occluded = !self.window.occlusionState.contains(.visible)
            self.updatePauseState()
        }
    }

    private func updatePauseState() {
        skView.isPaused = hiddenByUser || occluded
    }

    func setAlwaysOnTop(_ onTop: Bool) {
        window.level = onTop ? .floating : .normal
    }

    func positionBottomRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        window.setFrameOrigin(CGPoint(
            x: visible.maxX - Self.windowSize.width - Self.screenMargin,
            y: visible.minY + Self.screenMargin
        ))
    }

    // MARK: - Peek mode

    private var prePeekOrigin: CGPoint?

    /// Slides the window mostly below the screen edge so only the top of
    /// the character (ears + eyes) peeks up — used during fullscreen video.
    func setPeeking(_ peeking: Bool) {
        if peeking {
            guard prePeekOrigin == nil, let screen = window.screen ?? NSScreen.main else { return }
            prePeekOrigin = window.frame.origin
            var frame = window.frame
            frame.origin.y = screen.frame.minY - (Self.windowSize.height - 100)
            window.setFrame(frame, display: true, animate: true)
        } else if let restore = prePeekOrigin {
            prePeekOrigin = nil
            var frame = window.frame
            frame.origin = restore
            window.setFrame(frame, display: true, animate: true)
            clampToScreen()
        }
    }

    var isPeeking: Bool { prePeekOrigin != nil }

    /// Clamps the window so at least a paw's worth of character stays on
    /// screen after display changes.
    func clampToScreen() {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        var origin = window.frame.origin
        origin.x = min(max(origin.x, visible.minX - Self.windowSize.width + 80),
                       visible.maxX - 80)
        origin.y = min(max(origin.y, visible.minY - 40), visible.maxY - 80)
        if origin != window.frame.origin {
            window.setFrameOrigin(origin)
        }
    }

    private func savedPosition() -> CGPoint? {
        guard let preferences else { return nil }
        for screen in NSScreen.screens {
            if let saved = preferences.position(for: screen) {
                let visible = screen.visibleFrame.insetBy(dx: -Self.windowSize.width + 80, dy: -40)
                if visible.contains(saved) {
                    return saved
                }
            }
        }
        return nil
    }

    private func persistPosition() {
        guard let screen = window.screen else { return }
        preferences?.savePosition(window.frame.origin, for: screen)
    }

    // MARK: - Scene swapping

    func present(scene: SKScene) {
        skView.presentScene(scene)
    }

    /// Updates the character's interactive bounds (scene coordinates), e.g.
    /// after switching characters.
    func updateHitRect(_ hitRect: CGRect) {
        sceneHitRect = hitRect.intersection(CGRect(origin: .zero, size: Self.windowSize))
    }

    // MARK: - Interaction

    /// `hitRect` is the character's interactive bounds in scene coordinates.
    func enableInteraction(hitRect: CGRect) {
        sceneHitRect = hitRect.intersection(CGRect(origin: .zero, size: Self.windowSize))

        // Global monitor covers pointer movement over other apps; the local
        // monitor covers movement while our (non-ignoring) window is hit.
        let globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] _ in
            self?.refreshHoverState()
        })
        if let globalMonitor {
            eventMonitors.append(globalMonitor)
        }
        let localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] event in
            self?.refreshHoverState()
            return event
        })
        if let localMonitor {
            eventMonitors.append(localMonitor)
        }

        skView.mouseDownHandler = { [weak self] event in
            self?.dragStartLocation = NSEvent.mouseLocation
            self?.didDrag = false
        }
        skView.mouseDraggedHandler = { [weak self] event in
            self?.handleDragged()
        }
        skView.mouseUpHandler = { [weak self] _ in
            self?.handleMouseUp()
        }
    }

    private func refreshHoverState() {
        let screenRect = CGRect(
            x: window.frame.origin.x + sceneHitRect.origin.x,
            y: window.frame.origin.y + sceneHitRect.origin.y,
            width: sceneHitRect.width,
            height: sceneHitRect.height
        )
        let inside = screenRect.contains(NSEvent.mouseLocation)
        if window.ignoresMouseEvents != !inside {
            window.ignoresMouseEvents = !inside
        }
        if inside, !pointerInside {
            petHandler?(.hover)
        }
        pointerInside = inside
    }

    private func handleDragged() {
        guard let start = dragStartLocation else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x
        let dy = now.y - start.y
        if !didDrag, abs(dx) < 3, abs(dy) < 3 {
            return   // jitter, not a drag yet
        }
        didDrag = true
        window.setFrameOrigin(CGPoint(x: window.frame.origin.x + dx,
                                      y: window.frame.origin.y + dy))
        dragStartLocation = now

        let time = Date.timeIntervalSinceReferenceDate
        let dt = max(0.008, time - lastDragTime)
        lastDragTime = time
        dragVelocityHandler?(CGVector(dx: dx / dt, dy: dy / dt))
    }

    private func handleMouseUp() {
        if didDrag {
            persistPosition()
            dragVelocityHandler?(.zero)
            dragEndedHandler?()
        } else {
            petHandler?(.click)
        }
        dragStartLocation = nil
        didDrag = false
    }
}

extension OverlayWindowController: RenderControlling {
    func setPreferredFPS(_ fps: Int) {
        skView.preferredFramesPerSecond = fps
    }

    func setRenderingPaused(_ paused: Bool) {
        if paused {
            skView.isPaused = true
        } else {
            updatePauseState()
        }
    }
}
