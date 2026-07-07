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
    }

    func show() {
        positionBottomRight()
        window.orderFrontRegardless()
    }

    func positionBottomRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        window.setFrameOrigin(CGPoint(
            x: visible.maxX - Self.windowSize.width - Self.screenMargin,
            y: visible.minY + Self.screenMargin
        ))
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
    }

    private func handleMouseUp() {
        if didDrag {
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
        skView.isPaused = paused
    }
}
