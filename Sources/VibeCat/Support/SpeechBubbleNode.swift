import SpriteKit

/// Pixel-styled speech bubble shown above the character. One bubble per
/// scene; showing a new message replaces the current one.
final class SpeechBubbleNode: SKNode {
    private var background = SKShapeNode()
    private let label = SKLabelNode(fontNamed: "Menlo-Bold")

    private(set) var isShowing = false

    override init() {
        super.init()
        label.fontSize = 10
        label.fontColor = NSColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1)
        label.verticalAlignmentMode = .center
        zPosition = 50
        alpha = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SpeechBubbleNode does not support NSCoding")
    }

    func show(_ text: String, duration: TimeInterval, sceneWidth: CGFloat) {
        removeAllActions()
        background.removeFromParent()
        label.removeFromParent()

        label.text = text
        let textWidth = min(label.frame.width, sceneWidth - 28)
        let bubbleRect = CGRect(x: -textWidth / 2 - 8, y: -11, width: textWidth + 16, height: 22)

        let path = CGMutablePath()
        path.addRoundedRect(in: bubbleRect, cornerWidth: 4, cornerHeight: 4)
        // Little tail pointing down at the character.
        path.move(to: CGPoint(x: -4, y: -10))
        path.addLine(to: CGPoint(x: 0, y: -17))
        path.addLine(to: CGPoint(x: 4, y: -10))
        background = SKShapeNode(path: path)
        background.fillColor = NSColor(red: 0.98, green: 0.98, blue: 0.97, alpha: 1)
        background.strokeColor = NSColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1)
        background.lineWidth = 2
        addChild(background)
        addChild(label)

        isShowing = true
        setScale(0.6)
        let pop = SKAction.group([
            .fadeAlpha(to: 1, duration: 0.12),
            .sequence([.scale(to: 1.06, duration: 0.14), .scale(to: 1.0, duration: 0.1)])
        ])
        run(.sequence([
            pop,
            .wait(forDuration: duration),
            .fadeAlpha(to: 0, duration: 0.35),
            .run { [weak self] in self?.isShowing = false }
        ]))
    }

    func dismiss() {
        guard isShowing else { return }
        removeAllActions()
        isShowing = false
        run(.fadeAlpha(to: 0, duration: 0.2))
    }
}
