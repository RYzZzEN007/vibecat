import SpriteKit

/// A light verlet-simulated rope pinned at both ends, rendered as a smooth
/// stroked path. Used for the dangling earphone wire so it swings naturally
/// with the character's motion.
final class CableNode: SKShapeNode {
    private var points: [CGPoint]
    private var previous: [CGPoint]
    private let segmentLength: CGFloat
    private let pointCount: Int
    private var impulseX: CGFloat = 0

    /// Wire ends, in the parent node's coordinate space. Updated every frame
    /// by the owner before `step`.
    var startAnchor: CGPoint
    var endAnchor: CGPoint

    /// When > 0, rendered points are quantized to this grid and joined with
    /// straight segments — a chunky wire for pixel-art characters.
    var pixelSnap: CGFloat = 0

    /// `slack` > 1 makes the wire longer than the straight-line distance so
    /// it drapes instead of pulling taut.
    init(from start: CGPoint, to end: CGPoint, slack: CGFloat = 1.28, pointCount: Int = 9) {
        let count = max(4, pointCount)
        self.pointCount = count
        startAnchor = start
        endAnchor = end
        let distance = hypot(end.x - start.x, end.y - start.y)
        segmentLength = distance * slack / CGFloat(count - 1)
        points = (0..<count).map { index in
            let t = CGFloat(index) / CGFloat(count - 1)
            return CGPoint(x: start.x + (end.x - start.x) * t,
                           y: start.y + (end.y - start.y) * t)
        }
        previous = points
        super.init()
        lineWidth = 3
        lineCap = .round
        lineJoin = .round
        fillColor = .clear
        isAntialiased = true
        rebuildPath()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("CableNode does not support NSCoding")
    }

    // Auto-sleep: once the rope has settled and the anchors stop moving,
    // integration is skipped so an idle/sleeping character costs nothing here.
    private var quietFrames = 0
    private var lastStartAnchor = CGPoint.zero
    private var lastEndAnchor = CGPoint.zero

    /// Horizontal kick (e.g. from a head bob) that decays over a few frames.
    func addImpulse(_ dx: CGFloat) {
        impulseX += dx
        quietFrames = 0
    }

    func step(deltaTime: TimeInterval) {
        let anchorMovement = hypot(startAnchor.x - lastStartAnchor.x, startAnchor.y - lastStartAnchor.y)
            + hypot(endAnchor.x - lastEndAnchor.x, endAnchor.y - lastEndAnchor.y)
        lastStartAnchor = startAnchor
        lastEndAnchor = endAnchor
        if anchorMovement > 0.15 || abs(impulseX) > 0.01 {
            quietFrames = 0
        }
        guard quietFrames < 45 else { return }

        let dt = CGFloat(min(deltaTime, 1.0 / 30.0))
        let gravity: CGFloat = -560
        let damping: CGFloat = 0.985

        for i in 1..<(pointCount - 1) {
            let current = points[i]
            let vx = (current.x - previous[i].x) * damping + impulseX * dt
            let vy = (current.y - previous[i].y) * damping
            previous[i] = current
            points[i].x += vx
            points[i].y += vy + gravity * dt * dt
        }
        impulseX *= 0.6

        points[0] = startAnchor
        previous[0] = startAnchor
        points[pointCount - 1] = endAnchor
        previous[pointCount - 1] = endAnchor

        for _ in 0..<3 {
            relaxConstraints()
        }

        var totalMotion: CGFloat = 0
        for i in 1..<(pointCount - 1) {
            totalMotion += abs(points[i].x - previous[i].x) + abs(points[i].y - previous[i].y)
        }
        quietFrames = totalMotion < 0.35 ? quietFrames + 1 : 0

        rebuildPath()
    }

    private func relaxConstraints() {
        for i in 0..<(pointCount - 1) {
            var a = points[i]
            var b = points[i + 1]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let distance = max(0.0001, hypot(dx, dy))
            let correction = (distance - segmentLength) / distance * 0.5
            let ox = dx * correction
            let oy = dy * correction
            if i != 0 {
                a.x += ox
                a.y += oy
            }
            if i + 1 != pointCount - 1 {
                b.x -= ox
                b.y -= oy
            }
            points[i] = a
            points[i + 1] = b
        }
    }

    private func rebuildPath() {
        let path = CGMutablePath()
        if pixelSnap > 0 {
            let snapped = points.map { point in
                CGPoint(x: (point.x / pixelSnap).rounded() * pixelSnap,
                        y: (point.y / pixelSnap).rounded() * pixelSnap)
            }
            path.move(to: snapped[0])
            for point in snapped.dropFirst() {
                path.addLine(to: point)
            }
        } else {
            path.move(to: points[0])
            for i in 1..<(pointCount - 1) {
                let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2,
                                  y: (points[i].y + points[i + 1].y) / 2)
                path.addQuadCurve(to: mid, control: points[i])
            }
            if let last = points.last {
                path.addLine(to: last)
            }
        }
        self.path = path
    }
}
