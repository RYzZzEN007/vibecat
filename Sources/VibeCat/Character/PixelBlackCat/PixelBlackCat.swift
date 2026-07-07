import SpriteKit

/// An original chibi pixel-art black cat wearing wired earphones. Textures
/// are authored on a small logical pixel grid (`PixelCanvas`) and scaled up
/// with nearest-neighbor filtering, so it renders as crisp pixel art.
/// Animation follows pixel-art convention: frame swaps (blink, tail) and
/// pixel-aligned translations rather than free rotation.
final class PixelBlackCat: SKNode, Character {

    /// Logical pixel size in points.
    private static let px: CGFloat = 4

    // MARK: - Palette

    private enum Palette {
        static let ink = NSColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)         // outline
        static let fur = NSColor(red: 0.16, green: 0.16, blue: 0.19, alpha: 1)         // charcoal black
        static let furShade = NSColor(red: 0.11, green: 0.11, blue: 0.14, alpha: 1)
        static let chest = NSColor(red: 0.30, green: 0.30, blue: 0.34, alpha: 1)       // lighter patch
        static let paw = NSColor(red: 0.22, green: 0.22, blue: 0.26, alpha: 1)
        static let pink = NSColor(red: 0.95, green: 0.57, blue: 0.62, alpha: 1)
        static let amber = NSColor(red: 1.0, green: 0.72, blue: 0.28, alpha: 1)        // eyes
        static let lightGray = NSColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1)
        static let budWhite = NSColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1)
        static let cableDefault = NSColor(red: 0.88, green: 0.88, blue: 0.88, alpha: 1)
    }

    // MARK: - Layout (root/head-local points)

    private enum Layout {
        static let headRest = CGPoint(x: 0, y: 16)
        static let headSleep = CGPoint(x: 0, y: 4)
        static let earPosition = CGPoint(x: 32, y: 46)
        static let earRestRotation: CGFloat = 0.07
        static let earSleepExtra: CGFloat = 0.26
        static let budCableStart = CGPoint(x: 62, y: -16)   // head-local
        static let junctionOffset = CGPoint(x: 0, y: -60)   // head-local
        static let cableExit = CGPoint(x: 24, y: -112)
        static let pawRest = CGPoint(x: 22, y: -22)         // body-local
    }

    // MARK: - Nodes

    private let glow = SKShapeNode(circleOfRadius: 78)
    private var body = SKSpriteNode()
    private var pawR = SKSpriteNode()
    private let head = SKNode()
    private var headSprite = SKSpriteNode()
    private var earL = SKSpriteNode()
    private var earR = SKSpriteNode()
    private var eyes = SKSpriteNode()
    private var tail = SKSpriteNode()
    private var mainCable: CableNode!
    private let budCables = SKShapeNode()
    private var junctionBead = SKSpriteNode()
    private let zzz = SKNode()

    // MARK: - Textures

    private var eyeTextures: [EyeMode: SKTexture] = [:]
    private var tailFrames: [SKTexture] = []
    private var tailSleepFrame: SKTexture!

    private enum EyeMode {
        case open, half, closed, dizzy
    }
    private var currentEyeMode: EyeMode = .open

    // MARK: - Behaviour state (mirrors EarphoneCat's state machine)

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
    private var happyUntil: TimeInterval = 0
    private var dizzyUntil: TimeInterval = 0
    private var lastHoverWiggle: TimeInterval = 0
    private var clock: TimeInterval = 0

    // MARK: - Character conformance

    var node: SKNode { self }

    let hitBounds = CGRect(x: -72, y: -110, width: 144, height: 198)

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

    // MARK: - Texture construction

    private func buildGlow() {
        glow.fillColor = Palette.cableDefault.withAlphaComponent(0.15)
        glow.strokeColor = .clear
        glow.position = CGPoint(x: 0, y: -14)
        glow.zPosition = -2
        glow.blendMode = .add
        glow.alpha = 0
        addChild(glow)
    }

    private func buildBody() {
        let c = PixelCanvas(width: 28, height: 18)
        c.fillEllipse(cx: 14, cy: 9, rx: 13.5, ry: 8.7, Palette.ink)
        c.fillEllipse(cx: 14, cy: 9, rx: 12.5, ry: 7.7, Palette.fur)
        // Belly shading.
        c.fillEllipse(cx: 14, cy: 15, rx: 8, ry: 2.8, Palette.furShade)
        // Lighter chest patch peeking below the chin — tall soft oval.
        c.fillEllipse(cx: 14, cy: 7.5, rx: 3.2, ry: 3.8, Palette.chest)
        // Left front paw (the right one is a separate sprite so it can lick).
        c.fillRect(4, 13, 6, 1, Palette.ink)
        c.fillRect(4, 14, 6, 3, Palette.paw)
        c.set(4, 14, Palette.ink)
        c.set(9, 14, Palette.ink)

        body = c.sprite(scale: Self.px)
        body.position = CGPoint(x: 0, y: -58)
        body.zPosition = 0
        addChild(body)

        let pawCanvas = PixelCanvas(width: 6, height: 5)
        pawCanvas.fillRect(0, 0, 6, 5, Palette.ink)
        pawCanvas.fillRect(1, 1, 4, 3, Palette.paw)
        pawR = pawCanvas.sprite(scale: Self.px)
        // Paw is a child of the body sprite; compensate for the parent's
        // texture scale so the paw isn't scaled twice.
        pawR.setScale(1)
        pawR.position = CGPoint(x: Layout.pawRest.x / Self.px, y: Layout.pawRest.y / Self.px)
        pawR.zPosition = 0.3
        body.addChild(pawR)
    }

    private func buildHead() {
        head.position = Layout.headRest
        head.zPosition = 1.0
        addChild(head)

        let c = PixelCanvas(width: 34, height: 26)
        c.fillEllipse(cx: 17, cy: 13, rx: 16.5, ry: 12.5, Palette.ink)
        c.fillEllipse(cx: 17, cy: 13, rx: 15.5, ry: 11.5, Palette.fur)
        // Nose + tiny mouth.
        c.fillRect(16, 16, 2, 1, Palette.pink)
        c.set(14, 18, Palette.lightGray)
        c.set(15, 19, Palette.lightGray)
        c.set(16, 19, Palette.lightGray)
        c.set(17, 18, Palette.lightGray)
        // Whisker dashes.
        for y in [13, 16] {
            c.set(2, y, Palette.lightGray)
            c.set(3, y, Palette.lightGray)
            c.set(30, y, Palette.lightGray)
            c.set(31, y, Palette.lightGray)
        }
        // Wired earbuds hugging the sides of the head.
        c.fillRect(0, 12, 2, 4, Palette.budWhite)
        c.fillRect(32, 12, 2, 4, Palette.budWhite)
        c.set(1, 13, Palette.lightGray)
        c.set(32, 13, Palette.lightGray)

        headSprite = c.sprite(scale: Self.px)
        headSprite.zPosition = 0
        head.addChild(headSprite)

        earL = makeEar()
        earL.position = CGPoint(x: -Layout.earPosition.x, y: Layout.earPosition.y)
        earL.zRotation = Layout.earRestRotation
        earR = makeEar()
        earR.xScale = -earR.xScale
        earR.position = Layout.earPosition
        earR.zRotation = -Layout.earRestRotation
        for ear in [earL, earR] {
            ear.zPosition = -0.1
            head.addChild(ear)
        }

        buildEyes()
    }

    private func makeEar() -> SKSpriteNode {
        let c = PixelCanvas(width: 11, height: 9)
        // Chunky triangle: (lo, hi) span per row, apex at top.
        let spans: [(Int, Int)] = [(5, 5), (4, 6), (4, 6), (3, 7), (3, 7), (2, 8), (2, 8), (1, 9), (1, 9)]
        for (y, span) in spans.enumerated() {
            for x in span.0...span.1 {
                let isEdge = (x == span.0 || x == span.1 || y == 0)
                c.set(x, y, isEdge ? Palette.ink : Palette.fur)
            }
        }
        // Pink inner ear — a fuller triangle.
        c.set(5, 4, Palette.pink)
        c.fillRect(4, 5, 3, 1, Palette.pink)
        c.fillRect(4, 6, 3, 1, Palette.pink)
        c.fillRect(3, 7, 5, 1, Palette.pink)

        let sprite = c.sprite(scale: Self.px)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.1)
        return sprite
    }

    private func buildEyes() {
        eyeTextures[.open] = makeEyeTexture(mode: .open)
        eyeTextures[.half] = makeEyeTexture(mode: .half)
        eyeTextures[.closed] = makeEyeTexture(mode: .closed)
        eyeTextures[.dizzy] = makeEyeTexture(mode: .dizzy)

        eyes = SKSpriteNode(texture: eyeTextures[.open])
        eyes.setScale(Self.px)
        eyes.position = CGPoint(x: 0, y: 6)
        eyes.zPosition = 0.2
        head.addChild(eyes)
    }

    private func makeEyeTexture(mode: EyeMode) -> SKTexture {
        let c = PixelCanvas(width: 26, height: 9)
        for x0 in [3, 17] {
            switch mode {
            case .open, .half:
                // Big amber eye with pupil + white sparkle.
                c.fillEllipse(cx: CGFloat(x0) + 3, cy: 4.5, rx: 3.4, ry: 3.9, Palette.ink)
                c.fillEllipse(cx: CGFloat(x0) + 3, cy: 4.5, rx: 2.9, ry: 3.4, Palette.amber)
                c.fillRect(x0 + 2, 4, 2, 3, Palette.ink)
                c.set(x0 + 4, 2, .white)
                if mode == .half {
                    // Lid covers the top — lost in the music.
                    for y in 0...2 {
                        for x in (x0 - 1)...(x0 + 7) { c.clear(x, y) }
                    }
                    c.fillRect(x0, 3, 6, 1, Palette.furShade)
                }
            case .closed:
                // Content "‿" arc.
                c.set(x0, 4, Palette.lightGray)
                c.set(x0 + 1, 5, Palette.lightGray)
                c.set(x0 + 2, 5, Palette.lightGray)
                c.set(x0 + 3, 5, Palette.lightGray)
                c.set(x0 + 4, 5, Palette.lightGray)
                c.set(x0 + 5, 4, Palette.lightGray)
            case .dizzy:
                // × eyes.
                for (dx, dy) in [(0, 2), (4, 2), (1, 3), (3, 3), (2, 4), (1, 5), (3, 5), (0, 6), (4, 6)] {
                    c.set(x0 + dx + 1, dy, Palette.amber)
                }
            }
        }
        return c.texture()
    }

    private func buildTail() {
        for bend in [CGFloat(-1), 0, 1] {
            tailFrames.append(makeTailTexture(bend: bend, sleeping: false))
        }
        tailSleepFrame = makeTailTexture(bend: 0, sleeping: true)

        tail = SKSpriteNode(texture: tailFrames[1])
        tail.setScale(Self.px)
        tail.anchorPoint = CGPoint(x: 0.1, y: 0.05)
        tail.position = CGPoint(x: 36, y: -90)
        tail.zPosition = -0.5
        addChild(tail)
    }

    private func makeTailTexture(bend: CGFloat, sleeping: Bool) -> SKTexture {
        let c = PixelCanvas(width: 17, height: 19)
        var points: [(Int, Int)] = []
        let steps = 26
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x: CGFloat
            let y: CGFloat
            if sleeping {
                // Low arc wrapped around the front.
                x = 1 + 13 * t
                y = 17 - 4.5 * sin(.pi * t)
            } else {
                x = 2 + 9 * t + bend * sin(.pi * t) * 3
                y = 17 - 15 * t
            }
            points.append((Int(x.rounded()), Int(y.rounded())))
        }
        for (x, y) in points {                      // outline pass
            c.fillRect(x - 1, y - 2, 4, 4, Palette.ink)
        }
        for (i, (x, y)) in points.enumerated() {    // core pass, lighter tip
            let color = i > Int(0.75 * CGFloat(steps)) ? Palette.lightGray : Palette.fur
            c.fillRect(x, y - 1, 2, 2, color)
        }
        return c.texture()
    }

    private func buildCables() {
        budCables.strokeColor = Palette.cableDefault
        budCables.fillColor = .clear
        budCables.lineWidth = 3
        budCables.lineCap = .square
        budCables.zPosition = 1.42
        addChild(budCables)

        let junctionStart = rootPoint(headLocal: Layout.junctionOffset)
        mainCable = CableNode(from: junctionStart, to: Layout.cableExit, slack: 1.26, pointCount: 9)
        mainCable.strokeColor = Palette.cableDefault
        mainCable.lineWidth = Self.px
        mainCable.pixelSnap = Self.px
        mainCable.zPosition = 0.5
        addChild(mainCable)

        let beadCanvas = PixelCanvas(width: 2, height: 2)
        beadCanvas.fillRect(0, 0, 2, 2, Palette.budWhite)
        junctionBead = beadCanvas.sprite(scale: Self.px)
        junctionBead.zPosition = 0.55
        junctionBead.position = junctionStart
        addChild(junctionBead)
    }

    private func buildZzz() {
        zzz.position = CGPoint(x: 48, y: 84)
        zzz.zPosition = 2
        zzz.alpha = 0
        let zCanvas = PixelCanvas(width: 5, height: 5)
        zCanvas.fillRect(0, 0, 5, 1, Palette.lightGray)
        zCanvas.set(3, 1, Palette.lightGray)
        zCanvas.set(2, 2, Palette.lightGray)
        zCanvas.set(1, 3, Palette.lightGray)
        zCanvas.fillRect(0, 4, 5, 1, Palette.lightGray)
        let texture = zCanvas.texture()

        for (offset, scale) in [(CGPoint(x: 0, y: 0), CGFloat(3.2)), (CGPoint(x: 13, y: 13), CGFloat(2.2))] {
            let z = SKSpriteNode(texture: texture)
            z.setScale(scale)
            z.position = offset
            zzz.addChild(z)
        }
        addChild(zzz)
    }

    // MARK: - State (same structure as EarphoneCat)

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
        resetPaw()

        nextBlink = .infinity
        nextTailFlick = .infinity
        nextPawLick = .infinity
        happyUntil = 0
        dizzyUntil = 0

        applyPose(headTo: Layout.headSleep,
                  earExtra: Layout.earSleepExtra,
                  animated: animated,
                  duration: 0.9)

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
        resetPaw()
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
    }

    private func applyPose(headTo: CGPoint, earExtra: CGFloat, animated: Bool, duration: TimeInterval) {
        let earLAngle = Layout.earRestRotation + earExtra
        if animated {
            let move = SKAction.move(to: headTo, duration: duration)
            move.timingMode = .easeInEaseOut
            head.run(move, withKey: "pose")
            earL.run(.rotate(toAngle: earLAngle, duration: duration), withKey: "pose")
            earR.run(.rotate(toAngle: -earLAngle, duration: duration), withKey: "pose")
        } else {
            head.removeAllActions()
            earL.removeAllActions()
            earR.removeAllActions()
            head.position = headTo
            earL.zRotation = earLAngle
            earR.zRotation = -earLAngle
        }
    }

    private func resetPaw() {
        pawR.removeAllActions()
        pawR.position = CGPoint(x: Layout.pawRest.x / Self.px, y: Layout.pawRest.y / Self.px)
    }

    private func scheduleIdleEvents() {
        nextBlink = clock + .random(in: 2.5...5)
        nextTailFlick = clock + .random(in: 3...8)
        nextPawLick = clock + .random(in: 12...28)
    }

    // MARK: - Events

    func onBeat(strength: Float) {
        guard isVibing else { return }
        bobDirection *= -1
        let energy = energySmoothed
        let punch = CGFloat(0.7 + 0.3 * max(0, min(1, strength)))
        // Pixel-aligned bob: amplitude in whole logical pixels.
        let amplitude = (Self.px * (1 + (2.5 * energy * punch).rounded()))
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
        // Pixel cats don't tilt — they judder.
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
        let cableColor = mix(color, with: .white, amount: 0.4)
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
        updateEyes()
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
                // Slow horizontal drift, one pixel at a time.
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

    private func updateEyes() {
        let mode: EyeMode
        if isSleeping || happyUntil > clock || blinkUntil > clock {
            mode = .closed
        } else if dizzyUntil > clock {
            mode = .dizzy
        } else if isVibing, band == .chill {
            mode = .half
        } else {
            mode = .open
        }
        if mode != currentEyeMode {
            currentEyeMode = mode
            eyes.texture = eyeTextures[mode]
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
        // Frame-swap animation: sine phase picks one of the three bends.
        let wave = (sin(tailPhase) * amplitude + 1) / 2       // 0…1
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

        let snap = Self.px
        let leftStart = rootPoint(headLocal: CGPoint(x: -Layout.budCableStart.x, y: Layout.budCableStart.y))
        let rightStart = rootPoint(headLocal: Layout.budCableStart)
        let path = CGMutablePath()
        for start in [leftStart, rightStart] {
            let s = CGPoint(x: (start.x / snap).rounded() * snap, y: (start.y / snap).rounded() * snap)
            let j = CGPoint(x: (junction.x / snap).rounded() * snap, y: (junction.y / snap).rounded() * snap)
            let mid = CGPoint(x: ((s.x + j.x) / 2 / snap).rounded() * snap,
                              y: ((s.y + j.y) / 2 / snap).rounded() * snap - snap * 2)
            path.move(to: s)
            path.addLine(to: mid)
            path.addLine(to: j)
        }
        budCables.path = path
    }

    private func updateScheduledEvents() {
        guard !isSleeping else { return }

        if clock >= nextBlink {
            nextBlink = clock + .random(in: isVibing ? 3...8 : 2.5...5.5)
            blinkUntil = clock + 0.12   // frame-swap blink, handled by updateEyes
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
        // Positions are in the body sprite's (pre-scale) pixel space.
        let rest = CGPoint(x: Layout.pawRest.x / Self.px, y: Layout.pawRest.y / Self.px)
        let raised = CGPoint(x: rest.x - 2, y: rest.y + 7)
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

    private func mix(_ a: NSColor, with b: NSColor, amount: CGFloat) -> NSColor {
        guard let ca = a.usingColorSpace(.deviceRGB), let cb = b.usingColorSpace(.deviceRGB) else { return a }
        let t = max(0, min(1, amount))
        return NSColor(red: ca.redComponent + (cb.redComponent - ca.redComponent) * t,
                       green: ca.greenComponent + (cb.greenComponent - ca.greenComponent) * t,
                       blue: ca.blueComponent + (cb.blueComponent - ca.blueComponent) * t,
                       alpha: 1)
    }
}
