import AppKit
import SpriteKit

/// Borderless, transparent, always-on-top window that hosts the character's
/// SpriteKit scene. Sits in the bottom-right corner of the main screen.
final class OverlayWindowController {
    static let windowSize = CGSize(width: 220, height: 220)
    private static let screenMargin: CGFloat = 24

    let window: NSWindow
    private let skView: SKView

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
        // Click-through everywhere for now; Phase 4 narrows this to the
        // character's bounds for petting/dragging.
        window.ignoresMouseEvents = true

        skView = SKView(frame: CGRect(origin: .zero, size: size))
        skView.allowsTransparency = true
        skView.preferredFramesPerSecond = 30
        skView.ignoresSiblingOrder = false
        window.contentView = skView
        skView.presentScene(scene)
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
}

extension OverlayWindowController: RenderControlling {
    func setPreferredFPS(_ fps: Int) {
        skView.preferredFramesPerSecond = fps
    }

    func setRenderingPaused(_ paused: Bool) {
        skView.isPaused = paused
    }
}
