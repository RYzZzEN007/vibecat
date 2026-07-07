import AppKit
import SpriteKit

/// SKView that forwards mouse events to closures so the window controller
/// can implement petting and dragging without subclassing NSWindow.
final class InteractiveSKView: SKView {
    var mouseDownHandler: ((NSEvent) -> Void)?
    var mouseDraggedHandler: ((NSEvent) -> Void)?
    var mouseUpHandler: ((NSEvent) -> Void)?

    override func mouseDown(with event: NSEvent) {
        mouseDownHandler?(event)
    }

    override func mouseDragged(with event: NSEvent) {
        mouseDraggedHandler?(event)
    }

    override func mouseUp(with event: NSEvent) {
        mouseUpHandler?(event)
    }
}
