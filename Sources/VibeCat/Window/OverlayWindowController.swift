import AppKit
import SpriteKit

/// Borderless, transparent, always-on-top window that hosts the character's
/// SpriteKit scene. Sits in the bottom-right corner of the main screen.
final class OverlayWindowController {
    private static let windowSize = CGSize(width: 220, height: 220)
    private static let screenMargin: CGFloat = 24

    private let window: NSWindow
    private let skView: SKView

    init() {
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
        // Phase 1: fully click-through. Later phases restrict this to the
        // character's bounds so it can be petted/dragged.
        window.ignoresMouseEvents = true

        skView = SKView(frame: CGRect(origin: .zero, size: size))
        skView.allowsTransparency = true
        window.contentView = skView

        skView.presentScene(Self.makePlaceholderScene(size: size))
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

    /// Phase 1 placeholder: a gently pulsing circle proving the transparent
    /// overlay + SpriteKit rendering pipeline works.
    private static func makePlaceholderScene(size: CGSize) -> SKScene {
        let scene = SKScene(size: size)
        scene.backgroundColor = .clear

        let circle = SKShapeNode(circleOfRadius: 60)
        circle.fillColor = NSColor.systemOrange.withAlphaComponent(0.9)
        circle.strokeColor = .clear
        circle.position = CGPoint(x: size.width / 2, y: size.height / 2)
        scene.addChild(circle)

        let pulse = SKAction.repeatForever(.sequence([
            .scale(to: 1.06, duration: 1.2),
            .scale(to: 1.0, duration: 1.2)
        ]))
        pulse.timingMode = .easeInEaseOut
        circle.run(pulse)

        return scene
    }
}
