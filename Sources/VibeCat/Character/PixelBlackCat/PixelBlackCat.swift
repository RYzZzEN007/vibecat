import SpriteKit

/// An original chibi pixel-art black cat wearing wired earphones, drawn on a
/// logical pixel grid and scaled with nearest-neighbor filtering.
///
/// Anatomy: sitting pose — big rounded head with cheek bulges (~half the
/// total height), ears on top with the earbuds seated in them, chest/body
/// with two tucked front paws, and a curled tail that flicks.
///
/// All textures are built from a `CatPalette`, so fur/eye recoloring is a
/// cheap texture rebuild (palette indirection).
final class PixelBlackCat: SKNode, Character {

    /// Logical pixel size in points.
    private static let px: CGFloat = 4

    // MARK: - Palette

    struct CatPalette {
        var ink: NSColor
        var fur: NSColor
        var furShade: NSColor
        var furHighlight: NSColor
        var chest: NSColor
        var paw: NSColor
        var innerEar: NSColor
        var nose: NSColor
        var iris: NSColor
        var detail: NSColor        // whiskers, closed-eye arcs, mouth
        var bud: NSColor
        var cable: NSColor

        static func palette(forEyeColor id: String) -> CatPalette {
            var palette = CatPalette.black
            switch id {
            case "Green": palette.iris = NSColor(red: 0.45, green: 0.82, blue: 0.40, alpha: 1)
            case "Blue": palette.iris = NSColor(red: 0.45, green: 0.70, blue: 1.0, alpha: 1)
            default: break
            }
            return palette
        }

        static let black = CatPalette(
            ink: NSColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1),
            fur: NSColor(red: 0.16, green: 0.16, blue: 0.19, alpha: 1),
            furShade: NSColor(red: 0.11, green: 0.11, blue: 0.14, alpha: 1),
            furHighlight: NSColor(red: 0.24, green: 0.24, blue: 0.28, alpha: 1),
            chest: NSColor(red: 0.32, green: 0.32, blue: 0.36, alpha: 1),
            paw: NSColor(red: 0.23, green: 0.23, blue: 0.27, alpha: 1),
            innerEar: NSColor(red: 0.95, green: 0.57, blue: 0.62, alpha: 1),
            nose: NSColor(red: 0.95, green: 0.57, blue: 0.62, alpha: 1),
            iris: NSColor(red: 1.0, green: 0.72, blue: 0.28, alpha: 1),
            detail: NSColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1),
            bud: NSColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1),
            cable: NSColor(red: 0.88, green: 0.88, blue: 0.88, alpha: 1)
        )
    }

    private var palette: CatPalette = .black

    // MARK: - Layout (root/head-local points)

    private enum Layout {
        static let headRest = CGPoint(x: 0, y: 22)
        static let headSleep = CGPoint(x: 0, y: 10)
        static let earPosition = CGPoint(x: 21, y: 38)
        static let earRestRotation: CGFloat = 0.06
        static let earSleepExtra: CGFloat = 0.30
        static let eyePosition = CGPoint(x: 17, y: 6)     // head-local, ± x
        static let budCableStart = CGPoint(x: 25, y: 29)  // just below the buds
        static let junctionOffset = CGPoint(x: 0, y: -52) // below chin, head-local
        static let cableExit = CGPoint(x: 24, y: -116)
        static let pawRestL = CGPoint(x: -4.2, y: -6.2)   // body-sprite px coords
        static let pawRestR = CGPoint(x: 4.2, y: -6.2)
    }

    // MARK: - Nodes

    private let glow = SKShapeNode(circleOfRadius: 78)
    private var body = SKSpriteNode()
    private var pawL = SKSpriteNode()
    private var pawR = SKSpriteNode()
    private let head = SKNode()
    private var headSprite = SKSpriteNode()
    private var earL = SKSpriteNode()
    private var earR = SKSpriteNode()
    private var tail = SKSpriteNode()
    private var mainCable: CableNode!
    private let budCables = SKShapeNode()
    private var junctionBead = SKSpriteNode()
    private let zzz = SKNode()
    private var zzzSprites: [SKSpriteNode] = []

    // Eye assemblies: iris + movable pupil + sparkle + lid overlay.
    private var irises: [SKSpriteNode] = []
    private var pupils: [SKSpriteNode] = []
    private var lids: [SKSpriteNode] = []

    // MARK: - Textures (rebuilt on palette change)

    private enum LidMode {
        case open, half, closed, happy, dizzy
    }
    private var lidTextures: [LidMode: SKTexture] = [:]
    private var currentLidMode: LidMode = .open
    private var tailFrames: [SKTexture] = []
    private var tailSleepFrame: SKTexture!

    // MARK: - Behaviour state

    private(set) var state: CharacterState = .idle
    private var isSleeping: Bool { if case .sleeping = state { return true }; return false }
    private var isVibing: Bool { if case .vibing = state { return true }; return false }

    private var energyTarget: CGFloat = 0
    private var energySmoothed: CGFloat = 0

    private enum VibeBand { case chill, groove, hype }
    private var band: VibeBand = .groove

    private var tailPhase: CGFloat = 0
    private var tailCurl: CGFloat = 0
    private var tailFlickBoost: CGFloat = 0

    private var bobDirection: CGFloat = 1
    private var nextBlink: TimeInterval = .infinity
    private var blinkUntil: TimeInterval = 0
    private var nextTailFlick: TimeInterval = .infinity
    private var nextPawLick: TimeInterval = .infinity
    private var nextGlance: TimeInterval = .infinity
    private var glanceOffset = CGPoint.zero
    private var glanceUntil: TimeInterval = 0
    private var happyUntil: TimeInterval = 0
    private var dizzyUntil: TimeInterval = 0
    private var lastHoverWiggle: TimeInterval = 0
    private var clock: TimeInterval = 0

    // MARK: - Character conformance

    var node: SKNode { self }

    let hitBounds = CGRect(x: -70, y: -104, width: 140, height: 192)

    var preferredFPS: Int {
        switch state {
        case .sleeping: return 8
        case .idle: return 12
        case .vibing: return 60
        }
    }

    // MARK: - Init

    override init() {
        super.init()
        buildGlow()
        buildTail()
        buildBody()
        buildHead()
        buildCables()
        buildZzz()
        setState(.idle, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PixelBlackCat does not support NSCoding")
    }

    // MARK: - Construction

    private func buildGlow() {
        glow.fillColor = palette.cable.withAlphaComponent(0.15)
        glow.strokeColor = .clear
        glow.position = CGPoint(x: 0, y: -14)
        glow.zPosition = -2
        glow.blendMode = .add
        glow.alpha = 0
        addChild(glow)
    }

    private func buildBody() {
        body = SKSpriteNode(texture: makeBodyTexture())
        body.setScale(Self.px)
        body.position = CGPoint(x: 0, y: -64)
        body.zPosition = 0
        addChild(body)

        pawL = SKSpriteNode(texture: makePawTexture())
        pawR = SKSpriteNode(texture: makePawTexture())
        pawL.position = Layout.pawRestL
        pawR.position = Layout.pawRestR
        for paw in [pawL, pawR] {
            paw.zPosition = 0.3
            body.addChild(paw)
        }
    }

    private func buildHead() {
        head.position = Layout.headRest
        head.zPosition = 1.0
        addChild(head)

        headSprite = SKSpriteNode(texture: makeHeadTexture())
        headSprite.setScale(Self.px)
        headSprite.zPosition = 0
        head.addChild(headSprite)

        earL = SKSpriteNode(texture: makeEarTexture())
        earL.position = CGPoint(x: -Layout.earPosition.x, y: Layout.earPosition.y)
        earL.zRotation = Layout.earRestRotation
        earR = SKSpriteNode(texture: makeEarTexture())
        earR.xScale = -1
        earR.position = Layout.earPosition
        earR.zRotation = -Layout.earRestRotation
        for ear in [earL, earR] {
            ear.setScale(abs(ear.xScale) * 1)   // keep sign, texture is pre-scaled below
            ear.zPosition = -0.1
            head.addChild(ear)
        }
        earL.setScale(Self.px)
        earR.xScale = -Self.px
        earR.yScale = Self.px
        earL.anchorPoint = CGPoint(x: 0.5, y: 0.12)
        earR.anchorPoint = CGPoint(x: 0.5, y: 0.12)

        buildEyes()
    }

    private func buildEyes() {
        rebuildLidTextures()
        for side: CGFloat in [-1, 1] {
            let unit = SKNode()
            unit.position = CGPoint(x: side * Layout.eyePosition.x, y: Layout.eyePosition.y)
            unit.zPosition = 0.2
            head.addChild(unit)

            let iris = SKSpriteNode(texture: makeIrisTexture())
            iris.setScale(Self.px)
            unit.addChild(iris)
            irises.append(iris)

            let pupil = SKSpriteNode(texture: makePupilTexture())
            pupil.setScale(Self.px)
            pupil.zPosition = 0.05
            unit.addChild(pupil)
            pupils.append(pupil)

            let sparkle = SKSpriteNode(texture: makeSparkleTexture())
            sparkle.setScale(Self.px)
            sparkle.zPosition = 0.1
            sparkle.position = CGPoint(x: 4, y: 6)
            unit.addChild(sparkle)

            let lid = SKSpriteNode(texture: lidTextures[.open])
            lid.setScale(Self.px)
            lid.zPosition = 0.15
            unit.addChild(lid)
            lids.append(lid)
        }
    }

    private func buildCables() {
        // Bud cables run BEHIND the head: they drop from the earbuds, vanish
        // behind the skull, and re-emerge below the cheeks toward the
        // junction — no lines across the face.
        budCables.strokeColor = palette.cable
        budCables.fillColor = .clear
        budCables.lineWidth = 3
        budCables.lineCap = .square
        budCables.zPosition = 0.9
        addChild(budCables)

        let junctionStart = rootPoint(headLocal: Layout.junctionOffset)
        mainCable = CableNode(from: junctionStart, to: Layout.cableExit, slack: 1.26, pointCount: 9)
        mainCable.strokeColor = palette.cable
        mainCable.lineWidth = Self.px
        mainCable.pixelSnap = Self.px
        mainCable.zPosition = 0.5
        addChild(mainCable)

        let beadCanvas = PixelCanvas(width: 2, height: 2)
        beadCanvas.fillRect(0, 0, 2, 2, palette.bud)
        junctionBead = beadCanvas.sprite(scale: Self.px)
        junctionBead.zPosition = 0.55
        junctionBead.position = junctionStart
        addChild(junctionBead)
    }

    private func buildTail() {
        rebuildTailTextures()
        tail = SKSpriteNode(texture: tailFrames[1])
        tail.setScale(Self.px)
        tail.anchorPoint = CGPoint(x: 0.15, y: 0.1)
        tail.position = CGPoint(x: 28, y: -98)
        tail.zPosition = -0.5
        addChild(tail)
    }

    private func buildZzz() {
        zzz.position = CGPoint(x: 50, y: 82)
        zzz.zPosition = 2
        zzz.alpha = 0
        let texture = makeZzzTexture()
        for (offset, scale) in [(CGPoint(x: 0, y: 0), CGFloat(3.2)), (CGPoint(x: 13, y: 13), CGFloat(2.2))] {
            let z = SKSpriteNode(texture: texture)
            z.setScale(scale)
            z.position = offset
            zzz.addChild(z)
            zzzSprites.append(z)
        }
        addChild(zzz)
    }

    // MARK: - Texture builders (palette-driven)

    private func makeHeadTexture() -> SKTexture {
        let c = PixelCanvas(width: 36, height: 23)
        let cx: CGFloat = 18

        // Skull: main ellipse + soft cheek lobes + a chin ellipse so the
        // bottom stays round (no V-chin).
        c.fillEllipse(cx: cx, cy: 10.5, rx: 14.5, ry: 10.2, palette.ink)
        c.fillEllipse(cx: cx - 9, cy: 14, rx: 5.6, ry: 4.6, palette.ink)
        c.fillEllipse(cx: cx + 9, cy: 14, rx: 5.6, ry: 4.6, palette.ink)
        c.fillEllipse(cx: cx, cy: 16.5, rx: 9, ry: 5.4, palette.ink)
        c.fillEllipse(cx: cx, cy: 10.5, rx: 13.5, ry: 9.2, palette.fur)
        c.fillEllipse(cx: cx - 9, cy: 14, rx: 4.7, ry: 3.7, palette.fur)
        c.fillEllipse(cx: cx + 9, cy: 14, rx: 4.7, ry: 3.7, palette.fur)
        c.fillEllipse(cx: cx, cy: 16.5, rx: 8, ry: 4.4, palette.fur)

        // 1px crown highlight, upper-left.
        for (x, y) in [(11, 3), (12, 2), (13, 2), (14, 2), (15, 1), (16, 1), (17, 1)] {
            c.set(x, y, palette.furHighlight)
        }

        // Triangular nose, pointing down.
        c.fillRect(17, 13, 3, 1, palette.nose)
        c.set(18, 14, palette.nose)

        // Small tight "w" mouth right under the nose.
        c.set(17, 16, palette.detail)
        c.set(18, 17, palette.detail)
        c.set(19, 16, palette.detail)

        // Thin whiskers, 3 per side, hugging the cheeks.
        for (x, y) in [(2, 12), (3, 12), (1, 14), (2, 14), (3, 16), (4, 16)] {
            c.set(x, y, palette.detail)
            c.set(35 - x, y, palette.detail)
        }
        return c.texture()
    }

    private func makeEarTexture() -> SKTexture {
        let c = PixelCanvas(width: 13, height: 9)
        // Wider, cattier triangle: apex top, broad base; ink edges, fur fill.
        let spans: [(Int, Int)] = [(6, 6), (5, 7), (5, 7), (4, 8), (3, 9), (2, 10), (2, 10), (1, 11), (1, 11)]
        for (y, span) in spans.enumerated() {
            for x in span.0...span.1 {
                let isEdge = (x == span.0 || x == span.1 || y == 0)
                c.set(x, y, isEdge ? palette.ink : palette.fur)
            }
        }
        // Solid pink inner triangle with a small white earbud dot nestled in
        // it — reads as "bud in ear" without breaking the silhouette.
        c.set(6, 3, palette.innerEar)
        c.fillRect(5, 4, 3, 1, palette.innerEar)
        c.fillRect(5, 5, 3, 1, palette.innerEar)
        c.fillRect(4, 6, 5, 1, palette.innerEar)
        c.fillRect(4, 7, 5, 1, palette.innerEar)
        c.fillRect(5, 6, 2, 2, palette.bud)
        c.set(6, 7, palette.detail)
        return c.texture()
    }

    private func makeBodyTexture() -> SKTexture {
        let c = PixelCanvas(width: 30, height: 18)
        c.fillEllipse(cx: 15, cy: 9, rx: 14.5, ry: 8.9, palette.ink)
        c.fillEllipse(cx: 15, cy: 9, rx: 13.5, ry: 7.9, palette.fur)
        // Belly shading + left shoulder highlight.
        c.fillEllipse(cx: 15, cy: 15, rx: 8.5, ry: 2.6, palette.furShade)
        for (x, y) in [(5, 4), (6, 3), (7, 3)] {
            c.set(x, y, palette.furHighlight)
        }
        // Chest patch.
        c.fillEllipse(cx: 15, cy: 7.5, rx: 3.6, ry: 4.2, palette.chest)
        return c.texture()
    }

    private func makePawTexture() -> SKTexture {
        let c = PixelCanvas(width: 6, height: 4)
        c.fillRect(0, 0, 6, 4, palette.paw)
        c.fillRect(0, 0, 6, 1, palette.ink)      // seam against the belly
        c.set(0, 1, palette.ink)
        c.set(5, 1, palette.ink)
        c.set(3, 1, palette.ink)                 // toe seam
        c.set(3, 2, palette.ink)
        return c.texture()
    }

    private func makeIrisTexture() -> SKTexture {
        let c = PixelCanvas(width: 5, height: 6)
        c.fillRect(0, 0, 5, 6, palette.iris)
        // Rounded corners.
        for (x, y) in [(0, 0), (4, 0), (0, 5), (4, 5)] {
            c.clear(x, y)
        }
        return c.texture()
    }

    private func makePupilTexture() -> SKTexture {
        let c = PixelCanvas(width: 2, height: 3)
        c.fillRect(0, 0, 2, 3, palette.ink)
        return c.texture()
    }

    private func makeSparkleTexture() -> SKTexture {
        let c = PixelCanvas(width: 1, height: 1)
        c.set(0, 0, .white)
        return c.texture()
    }

    private func rebuildLidTextures() {
        // Lid canvas covers the iris (5×6) plus a 1px halo.
        func canvas() -> PixelCanvas { PixelCanvas(width: 7, height: 8) }

        let open = canvas()
        lidTextures[.open] = open.texture()

        let half = canvas()
        half.fillRect(0, 1, 7, 3, palette.fur)
        half.fillRect(1, 4, 5, 1, palette.furShade)
        lidTextures[.half] = half.texture()

        let closed = canvas()
        closed.fillRect(0, 0, 7, 8, palette.fur)
        closed.fillRect(2, 4, 3, 1, palette.detail)
        closed.set(1, 3, palette.detail)
        closed.set(5, 3, palette.detail)
        lidTextures[.closed] = closed.texture()

        let happy = canvas()
        happy.fillRect(0, 0, 7, 8, palette.fur)
        happy.set(1, 4, palette.detail)
        happy.fillRect(2, 3, 3, 1, palette.detail)
        happy.set(5, 4, palette.detail)
        lidTextures[.happy] = happy.texture()

        let dizzy = canvas()
        dizzy.fillRect(0, 0, 7, 8, palette.fur)
        for (x, y) in [(1, 1), (5, 1), (2, 2), (4, 2), (3, 3), (2, 4), (4, 4), (1, 5), (5, 5)] {
            dizzy.set(x, y, palette.iris)
        }
        lidTextures[.dizzy] = dizzy.texture()
    }

    private func rebuildTailTextures() {
        tailFrames = [makeTailTexture(bend: -1, sleeping: false),
                      makeTailTexture(bend: 0, sleeping: false),
                      makeTailTexture(bend: 1, sleeping: false)]
        tailSleepFrame = makeTailTexture(bend: 0, sleeping: true)
    }

    private func makeTailTexture(bend: CGFloat, sleeping: Bool) -> SKTexture {
        let c = PixelCanvas(width: 18, height: 17)
        var points: [(Int, Int)] = []
        let steps = 26
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x: CGFloat
            let y: CGFloat
            if sleeping {
                // Tight curl hugging the body.
                x = 1 + 13 * t
                y = 15 - 4.5 * sin(.pi * t)
            } else {
                // Curled up and around: rises then hooks inward.
                let angle = -0.2 + t * 1.85
                x = 2 + 11 * t - 2.5 * sin(angle * 2) * t
                y = 15 - 13.5 * t + bend * sin(.pi * t) * 2
            }
            points.append((Int(x.rounded()), Int(y.rounded())))
        }
        for (x, y) in points {
            c.fillRect(x - 1, y - 2, 4, 4, palette.ink)
        }
        for (i, (x, y)) in points.enumerated() {
            let color = i > Int(0.75 * CGFloat(steps)) ? palette.detail : palette.fur
            c.fillRect(x, y - 1, 2, 2, color)
        }
        return c.texture()
    }

    private func makeZzzTexture() -> SKTexture {
        let c = PixelCanvas(width: 5, height: 5)
        c.fillRect(0, 0, 5, 1, palette.detail)
        c.set(3, 1, palette.detail)
        c.set(2, 2, palette.detail)
        c.set(1, 3, palette.detail)
        c.fillRect(0, 4, 5, 1, palette.detail)
        return c.texture()
    }

    /// Rebuilds every texture from the current palette (fur/eye recolors).
    func applyPalette(_ newPalette: CatPalette) {
        palette = newPalette
        headSprite.texture = makeHeadTexture()
        earL.texture = makeEarTexture()
        earR.texture = makeEarTexture()
        body.texture = makeBodyTexture()
        pawL.texture = makePawTexture()
        pawR.texture = makePawTexture()
        for iris in irises { iris.texture = makeIrisTexture() }
        for pupil in pupils { pupil.texture = makePupilTexture() }
        rebuildLidTextures()
        for lid in lids { lid.texture = lidTextures[currentLidMode] }
        rebuildTailTextures()
        let zzzTexture = makeZzzTexture()
        for z in zzzSprites { z.texture = zzzTexture }
    }

    // MARK: - State machine

    func setState(_ newState: CharacterState, animated: Bool) {
        if case .vibing(let energy) = newState {
            energyTarget = CGFloat(max(0, min(1, energy)))
            if case .vibing = state {
                state = newState
                return
            }
        }
        state = newState

        switch newState {
        case .sleeping:
            applySleepingPose(animated: animated)
        case .idle:
            applyAwakePose(animated: animated)
            scheduleIdleEvents()
        case .vibing:
            applyAwakePose(animated: animated)
            nextPawLick = .infinity
            nextBlink = clock + .random(in: 3...8)
            nextTailFlick = .infinity
        }
    }

    private func applySleepingPose(animated: Bool) {
        removeAction(forKey: "sway")
        head.removeAction(forKey: "bob")
        body.removeAction(forKey: "squash")
        body.removeAction(forKey: "breathe")
        resetPaws()

        nextBlink = .infinity
        nextTailFlick = .infinity
        nextPawLick = .infinity
        nextGlance = .infinity
        happyUntil = 0
        dizzyUntil = 0

        applyPose(headTo: Layout.headSleep, earExtra: Layout.earSleepExtra,
                  animated: animated, duration: 0.9)

        let breathe = SKAction.repeatForever(.sequence([
            .scale(to: 1.03, duration: 1.9),
            .scale(to: 1.0, duration: 1.9)
        ]))
        breathe.timingMode = .easeInEaseOut
        body.run(breathe, withKey: "breathe")

        zzz.removeAllActions()
        if animated {
            zzz.run(.fadeAlpha(to: 1, duration: 1.2))
        } else {
            zzz.alpha = 1
        }
        zzz.run(.repeatForever(.sequence([
            .group([.moveBy(x: 3, y: 7, duration: 1.6), .fadeAlpha(to: 0.35, duration: 1.6)]),
            .group([.moveBy(x: -3, y: -7, duration: 0.01), .fadeAlpha(to: 1, duration: 0.6)])
        ])), withKey: "float")
    }

    private func applyAwakePose(animated: Bool) {
        body.removeAction(forKey: "breathe")
        resetPaws()
        happyUntil = 0
        dizzyUntil = 0

        applyPose(headTo: Layout.headRest, earExtra: 0, animated: animated, duration: 0.6)

        let breathe = SKAction.repeatForever(.sequence([
            .scale(to: 1.012, duration: 2.4),
            .scale(to: 1.0, duration: 2.4)
        ]))
        breathe.timingMode = .easeInEaseOut
        body.run(breathe, withKey: "breathe")

        zzz.removeAction(forKey: "float")
        if animated {
            zzz.run(.fadeAlpha(to: 0, duration: 0.4))
        } else {
            zzz.alpha = 0
        }
        nextGlance = clock + .random(in: 2...6)
    }

    private func applyPose(headTo: CGPoint, earExtra: CGFloat, animated: Bool, duration: TimeInterval) {
        let earAngle = Layout.earRestRotation + earExtra
        if animated {
            let move = SKAction.move(to: headTo, duration: duration)
            move.timingMode = .easeInEaseOut
            head.run(move, withKey: "pose")
            earL.run(.rotate(toAngle: earAngle, duration: duration), withKey: "pose")
            earR.run(.rotate(toAngle: -earAngle, duration: duration), withKey: "pose")
        } else {
            head.removeAllActions()
            earL.removeAllActions()
            earR.removeAllActions()
            head.position = headTo
            earL.zRotation = earAngle
            earR.zRotation = -earAngle
        }
    }

    private func resetPaws() {
        pawL.removeAllActions()
        pawR.removeAllActions()
        pawL.position = Layout.pawRestL
        pawR.position = Layout.pawRestR
    }

    private func scheduleIdleEvents() {
        nextBlink = clock + .random(in: 2.5...5)
        nextTailFlick = clock + .random(in: 3...8)
        nextPawLick = clock + .random(in: 12...28)
        nextGlance = clock + .random(in: 2...6)
    }

    // MARK: - Events

    func onBeat(strength: Float) {
        guard isVibing else { return }
        bobDirection *= -1
        let energy = energySmoothed
        let punch = CGFloat(0.7 + 0.3 * max(0, min(1, strength)))
        let amplitude = Self.px * (1 + (2.5 * energy * punch).rounded())
        let shimmy = bobDirection * Self.px * (energy > 0.45 ? 1 : 0)

        head.removeAction(forKey: "bob")
        let down = SKAction.move(to: CGPoint(x: Layout.headRest.x + shimmy,
                                             y: Layout.headRest.y - amplitude), duration: 0.07)
        down.timingMode = .easeOut
        let up = SKAction.move(to: Layout.headRest, duration: 0.18)
        up.timingMode = .easeInEaseOut
        head.run(.sequence([down, up]), withKey: "bob")

        body.removeAction(forKey: "squash")
        let squash = SKAction.scaleY(to: 1 - 0.06 * energy * punch, duration: 0.07)
        squash.timingMode = .easeOut
        let stretch = SKAction.scaleY(to: body.xScale, duration: 0.18)
        stretch.timingMode = .easeInEaseOut
        body.run(.sequence([squash, stretch]), withKey: "squash")

        if band == .hype {
            if action(forKey: "bounce") == nil {
                let hop = Self.px * (1 + (energy * 1.5).rounded())
                let upHop = SKAction.moveBy(x: 0, y: hop, duration: 0.09)
                upHop.timingMode = .easeOut
                let downHop = SKAction.moveBy(x: 0, y: -hop, duration: 0.16)
                downHop.timingMode = .easeIn
                run(.sequence([upHop, downHop]), withKey: "bounce")
            }
            for (ear, sign) in [(earL, CGFloat(1)), (earR, CGFloat(-1))] {
                ear.removeAction(forKey: "earBounce")
                ear.run(.sequence([
                    .rotate(toAngle: sign * (Layout.earRestRotation + 0.16), duration: 0.07),
                    .rotate(toAngle: sign * Layout.earRestRotation, duration: 0.18)
                ]), withKey: "earBounce")
            }
        }

        mainCable.addImpulse(bobDirection * (40 + 90 * energy))
    }

    func onTrackChange() {
        if isSleeping {
            earTwitch(earR)
            return
        }
        for (ear, sign) in [(earL, CGFloat(1)), (earR, CGFloat(-1))] {
            ear.removeAction(forKey: "perk")
            let perk = SKAction.sequence([
                .group([.rotate(toAngle: sign * 0.02, duration: 0.12),
                        .moveBy(x: 0, y: Self.px, duration: 0.12)]),
                .wait(forDuration: 0.35),
                .group([.rotate(toAngle: sign * Layout.earRestRotation, duration: 0.3),
                        .moveBy(x: 0, y: -Self.px, duration: 0.3)])
            ])
            perk.timingMode = .easeInEaseOut
            ear.run(perk, withKey: "perk")
        }
        head.removeAction(forKey: "bob")
        let lift = SKAction.sequence([
            .move(to: CGPoint(x: Layout.headRest.x, y: Layout.headRest.y + Self.px), duration: 0.12),
            .wait(forDuration: 0.3),
            .move(to: Layout.headRest, duration: 0.25)
        ])
        lift.timingMode = .easeInEaseOut
        head.run(lift, withKey: "bob")
    }

    func onSkipSpam() {
        guard !isSleeping else { return }
        dizzyUntil = clock + 1.6
        removeAction(forKey: "purr")
        var judder: [SKAction] = []
        for i in 0..<5 {
            judder.append(.moveBy(x: (i % 2 == 0 ? Self.px : -Self.px), y: 0, duration: 0.08))
        }
        judder.append(.moveBy(x: -Self.px, y: 0, duration: 0.1))
        run(.sequence(judder), withKey: "purr")
    }

    func onPet(_ gesture: PetGesture) {
        switch gesture {
        case .hover:
            guard clock - lastHoverWiggle > 1.5, !isSleeping else { return }
            lastHoverWiggle = clock
            earTwitch(earL)
            earTwitch(earR)
        case .click:
            if isSleeping {
                earTwitch(earR)
                return
            }
            happyUntil = clock + 1.1
            removeAction(forKey: "purr")
            var wiggles: [SKAction] = []
            for i in 0..<4 {
                wiggles.append(.moveBy(x: (i % 2 == 0 ? Self.px : -Self.px), y: 0, duration: 0.07))
            }
            run(.sequence(wiggles), withKey: "purr")
        }
    }

    func onDropped() {
        body.removeAction(forKey: "squash")
        let land = SKAction.sequence([
            .group([.scaleX(to: 1.12, duration: 0.08), .scaleY(to: 0.85, duration: 0.08)]),
            .group([.scaleX(to: 0.96, duration: 0.12), .scaleY(to: 1.06, duration: 0.12)]),
            .group([.scaleX(to: 1.0, duration: 0.15), .scaleY(to: 1.0, duration: 0.15)])
        ])
        land.timingMode = .easeInEaseOut
        body.run(land, withKey: "squash")
    }

    func setAccentColor(_ color: NSColor) {
        let cableColor = mixColor(color, with: .white, amount: 0.4)
        mainCable.strokeColor = cableColor
        budCables.strokeColor = cableColor
        glow.fillColor = color.withAlphaComponent(0.16)
        if glow.alpha == 0 {
            glow.run(.fadeAlpha(to: 1, duration: 0.8))
        }
    }

    private func earTwitch(_ ear: SKSpriteNode) {
        let sign: CGFloat = ear === earL ? 1 : -1
        let rest = sign * (Layout.earRestRotation + (isSleeping ? Layout.earSleepExtra : 0))
        ear.removeAction(forKey: "twitch")
        ear.run(.sequence([
            .rotate(toAngle: rest + sign * 0.12, duration: 0.07),
            .rotate(toAngle: rest, duration: 0.12),
            .rotate(toAngle: rest + sign * 0.06, duration: 0.07),
            .rotate(toAngle: rest, duration: 0.1)
        ]), withKey: "twitch")
    }

    // MARK: - Per-frame update

    func update(deltaTime: TimeInterval, currentTime: TimeInterval) {
        clock = currentTime
        let dt = CGFloat(deltaTime)

        energySmoothed += (energyTarget - energySmoothed) * min(1, dt * 3)
        updateBandIfNeeded()
        updateEyes(dt: dt)
        updateTail(dt: dt)
        updateCable(dt: deltaTime)
        updateScheduledEvents()
    }

    private func updateBandIfNeeded() {
        guard isVibing else { return }
        let e = energySmoothed
        let newBand: VibeBand
        switch band {
        case .chill: newBand = e > 0.37 ? (e > 0.70 ? .hype : .groove) : .chill
        case .groove: newBand = e < 0.29 ? .chill : (e > 0.70 ? .hype : .groove)
        case .hype: newBand = e < 0.62 ? (e < 0.29 ? .chill : .groove) : .hype
        }
        guard newBand != band else { return }
        band = newBand

        if band == .chill {
            if action(forKey: "sway") == nil {
                let sway = SKAction.repeatForever(.sequence([
                    .moveBy(x: Self.px, y: 0, duration: 1.3),
                    .moveBy(x: -Self.px, y: 0, duration: 1.3)
                ]))
                sway.timingMode = .easeInEaseOut
                run(sway, withKey: "sway")
            }
        } else {
            removeAction(forKey: "sway")
        }
    }

    private func updateEyes(dt: CGFloat) {
        let mode: LidMode
        if isSleeping {
            mode = .closed
        } else if happyUntil > clock {
            mode = .happy
        } else if blinkUntil > clock {
            mode = .closed
        } else if dizzyUntil > clock {
            mode = .dizzy
        } else if isVibing, band == .chill {
            mode = .half
        } else {
            mode = .open
        }
        if mode != currentLidMode {
            currentLidMode = mode
            for lid in lids { lid.texture = lidTextures[mode] }
            let pupilsVisible = (mode == .open || mode == .half)
            for pupil in pupils { pupil.alpha = pupilsVisible ? 1 : 0 }
        }

        // Pupil target: idle glances (eye-follow arrives with InputMonitor).
        let target = glanceUntil > clock ? glanceOffset : .zero
        for pupil in pupils {
            pupil.position = CGPoint(
                x: pupil.position.x + (target.x - pupil.position.x) * min(1, dt * 10),
                y: pupil.position.y + (target.y - pupil.position.y) * min(1, dt * 10)
            )
        }
    }

    private func updateTail(dt: CGFloat) {
        let speed: CGFloat
        let amplitude: CGFloat
        switch state {
        case .sleeping:
            speed = 0.4
            amplitude = 0.3
        case .idle:
            speed = 1.1 + tailFlickBoost * 5
            amplitude = 0.5 + tailFlickBoost * 0.5
        case .vibing:
            speed = 1.5 + 6 * energySmoothed
            amplitude = 0.7 + 0.3 * energySmoothed
        }
        tailFlickBoost = max(0, tailFlickBoost - dt * 0.8)
        tailPhase += dt * speed

        let curlTarget: CGFloat = isSleeping ? 1 : 0
        tailCurl += (curlTarget - tailCurl) * min(1, dt * 2.5)

        if tailCurl > 0.5 {
            if tail.texture !== tailSleepFrame {
                tail.texture = tailSleepFrame
            }
            return
        }
        let wave = (sin(tailPhase) * amplitude + 1) / 2
        let index = min(tailFrames.count - 1, max(0, Int(wave * 2.999)))
        if tail.texture !== tailFrames[index] {
            tail.texture = tailFrames[index]
        }
    }

    private var lastBudCableJunction = CGPoint(x: CGFloat.infinity, y: CGFloat.infinity)

    private func updateCable(dt: TimeInterval) {
        let junction = rootPoint(headLocal: Layout.junctionOffset)
        mainCable.startAnchor = junction
        mainCable.endAnchor = Layout.cableExit
        mainCable.step(deltaTime: dt)
        junctionBead.position = CGPoint(x: (junction.x / Self.px).rounded() * Self.px,
                                        y: (junction.y / Self.px).rounded() * Self.px)

        let junctionDelta = hypot(junction.x - lastBudCableJunction.x, junction.y - lastBudCableJunction.y)
        guard junctionDelta > 0.05 else { return }
        lastBudCableJunction = junction

        // Cables drop from the earbuds (in the ears, on top) and hug the
        // head's silhouette down to the junction under the chin.
        let snap = Self.px
        let path = CGMutablePath()
        for side: CGFloat in [-1, 1] {
            let start = rootPoint(headLocal: CGPoint(x: side * Layout.budCableStart.x, y: Layout.budCableStart.y))
            let waypoint = rootPoint(headLocal: CGPoint(x: side * 40, y: -30))
            let junctionPt = junction
            let pts = [start, waypoint, junctionPt].map { point in
                CGPoint(x: (point.x / snap).rounded() * snap, y: (point.y / snap).rounded() * snap)
            }
            path.move(to: pts[0])
            path.addLine(to: pts[1])
            path.addLine(to: pts[2])
        }
        budCables.path = path
    }

    private func updateScheduledEvents() {
        guard !isSleeping else { return }

        if clock >= nextBlink {
            nextBlink = clock + .random(in: isVibing ? 3...8 : 2.5...5.5)
            blinkUntil = clock + 0.12
        }

        if clock >= nextGlance {
            nextGlance = clock + .random(in: 3...9)
            glanceUntil = clock + .random(in: 0.8...1.8)
            glanceOffset = CGPoint(x: CGFloat.random(in: -4...4), y: CGFloat.random(in: -2...3))
        }

        guard case .idle = state else { return }

        if clock >= nextTailFlick {
            nextTailFlick = clock + .random(in: 3...9)
            tailFlickBoost = 1
        }

        if clock >= nextPawLick {
            nextPawLick = clock + .random(in: 14...30)
            runPawLick()
        }
    }

    private func runPawLick() {
        guard pawR.action(forKey: "lick") == nil else { return }
        let rest = Layout.pawRestR
        let raised = CGPoint(x: rest.x - 1.5, y: rest.y + 7)
        var sequence: [SKAction] = [.move(to: raised, duration: 0.3)]
        for _ in 0..<3 {
            sequence.append(.moveBy(x: 0, y: 1.2, duration: 0.16))
            sequence.append(.moveBy(x: 0, y: -1.2, duration: 0.16))
        }
        sequence.append(.wait(forDuration: 0.1))
        sequence.append(.move(to: rest, duration: 0.35))
        let lick = SKAction.sequence(sequence)
        lick.timingMode = .easeInEaseOut
        pawR.run(lick, withKey: "lick")

        head.removeAction(forKey: "bob")
        let tilt = SKAction.sequence([
            .move(to: CGPoint(x: Self.px, y: Layout.headRest.y - Self.px), duration: 0.3),
            .wait(forDuration: 1.1),
            .move(to: Layout.headRest, duration: 0.35)
        ])
        tilt.timingMode = .easeInEaseOut
        head.run(tilt, withKey: "bob")
    }

    // MARK: - Helpers

    private func rootPoint(headLocal point: CGPoint) -> CGPoint {
        CGPoint(x: head.position.x + point.x, y: head.position.y + point.y)
    }

    private func mixColor(_ a: NSColor, with b: NSColor, amount: CGFloat) -> NSColor {
        guard let ca = a.usingColorSpace(.deviceRGB), let cb = b.usingColorSpace(.deviceRGB) else { return a }
        let t = max(0, min(1, amount))
        return NSColor(red: ca.redComponent + (cb.redComponent - ca.redComponent) * t,
                       green: ca.greenComponent + (cb.greenComponent - ca.greenComponent) * t,
                       blue: ca.blueComponent + (cb.blueComponent - ca.blueComponent) * t,
                       alpha: 1)
    }
}
