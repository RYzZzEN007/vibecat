import SpriteKit

/// A chibi flat-design cat wearing wired earphones, drawn entirely with
/// SpriteKit shape nodes. First (and reference) implementation of `Character`.
final class EarphoneCat: SKNode, Character {

    // MARK: - Palette

    private enum Palette {
        static let fur = NSColor(red: 0.95, green: 0.64, blue: 0.36, alpha: 1)        // #F2A35C
        static let furShadow = NSColor(red: 0.87, green: 0.54, blue: 0.27, alpha: 1)  // #DE8A44
        static let cream = NSColor(red: 1.0, green: 0.95, blue: 0.89, alpha: 1)       // #FFF3E4
        static let dark = NSColor(red: 0.29, green: 0.20, blue: 0.15, alpha: 1)       // #4A3326
        static let pink = NSColor(red: 0.95, green: 0.57, blue: 0.62, alpha: 1)       // #F2919F
        static let budWhite = NSColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1)
        static let budGray = NSColor(red: 0.79, green: 0.79, blue: 0.81, alpha: 1)
        static let cableDefault = NSColor(red: 0.91, green: 0.91, blue: 0.91, alpha: 1)
    }

    // MARK: - Layout constants (root/head-local coordinate spaces)

    private enum Layout {
        static let headRest = CGPoint(x: 0, y: 16)
        static let headSleep = CGPoint(x: 0, y: 5)
        static let earLRest: CGFloat = 0.20
        static let earSleepExtra: CGFloat = 0.22
        static let earPosition = CGPoint(x: 27, y: 37)
        static let budOffset = CGPoint(x: 54, y: -4)
        static let budCableStart = CGPoint(x: 52, y: -16)   // stem tip, head-local
        static let junctionOffset = CGPoint(x: 0, y: -62)   // below chin, head-local
        static let cableExit = CGPoint(x: 24, y: -112)      // "pocket" off the bottom
    }

    // MARK: - Nodes

    private let glow = SKShapeNode(circleOfRadius: 82)
    private let body = SKShapeNode(ellipseOf: CGSize(width: 104, height: 84))
    private let belly = SKShapeNode(ellipseOf: CGSize(width: 54, height: 44))
    private var pawL = SKShapeNode()
    private var pawR = SKShapeNode()
    private let head = SKNode()
    private var earL = SKShapeNode()
    private var earR = SKShapeNode()
    private let eyesOpen = SKNode()
    private let eyesClosed = SKNode()
    private let eyesDizzy = SKNode()
    private var budL = SKNode()
    private var budR = SKNode()
    private var tailRoot = SKNode()
    private var tailSegments: [SKShapeNode] = []
    private var mainCable: CableNode!
    private let budCables = SKShapeNode()
    private let junctionBead = SKShapeNode(circleOfRadius: 3.2)
    private let zzz = SKNode()

    // MARK: - Behaviour state

    private(set) var state: CharacterState = .idle
    private var isSleeping: Bool { if case .sleeping = state { return true }; return false }
    private var isVibing: Bool { if case .vibing = state { return true }; return false }

    private var energyTarget: CGFloat = 0
    private var energySmoothed: CGFloat = 0

    private enum VibeBand { case chill, groove, hype }
    private var band: VibeBand = .groove

    private var tailPhase: CGFloat = 0
    private var tailCurl: CGFloat = 0          // 0 = free, 1 = curled (sleep)
    private var tailFlickBoost: CGFloat = 0

    private var bobDirection: CGFloat = 1
    private var nextBlink: TimeInterval = .infinity
    private var nextTailFlick: TimeInterval = .infinity
    private var nextPawLick: TimeInterval = .infinity
    private var happyUntil: TimeInterval = 0
    private var dizzyUntil: TimeInterval = 0
    private var lastHoverWiggle: TimeInterval = 0
    private var clock: TimeInterval = 0

    // MARK: - Character conformance

    var node: SKNode { self }

    let hitBounds = CGRect(x: -76, y: -110, width: 152, height: 196)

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
        buildEarphones()
        buildZzz()
        setState(.idle, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("EarphoneCat does not support NSCoding")
    }

    // MARK: - Construction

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
        body.fillColor = Palette.fur
        body.strokeColor = .clear
        body.position = CGPoint(x: 0, y: -58)
        body.zPosition = 0
        addChild(body)

        belly.fillColor = Palette.cream
        belly.strokeColor = .clear
        belly.position = CGPoint(x: 0, y: -8)
        belly.zPosition = 0.1
        body.addChild(belly)

        pawL = SKShapeNode(rect: CGRect(x: -13, y: -7.5, width: 26, height: 15), cornerRadius: 7.5)
        pawR = SKShapeNode(rect: CGRect(x: -13, y: -7.5, width: 26, height: 15), cornerRadius: 7.5)
        for (paw, x) in [(pawL, CGFloat(-20)), (pawR, CGFloat(20))] {
            paw.fillColor = Palette.cream
            paw.strokeColor = .clear
            paw.position = CGPoint(x: x, y: -38)
            paw.zPosition = 0.2
            body.addChild(paw)
        }
    }

    private func buildHead() {
        head.position = Layout.headRest
        head.zPosition = 1.0
        addChild(head)

        let headBase = SKShapeNode(circleOfRadius: 56)
        headBase.fillColor = Palette.fur
        headBase.strokeColor = .clear
        headBase.zPosition = 0
        head.addChild(headBase)

        earL = makeEar()
        earL.position = CGPoint(x: -Layout.earPosition.x, y: Layout.earPosition.y)
        earL.zRotation = Layout.earLRest
        earR = makeEar()
        earR.position = Layout.earPosition
        earR.zRotation = -Layout.earLRest
        for ear in [earL, earR] {
            ear.zPosition = -0.1
            head.addChild(ear)
        }

        // Tabby stripes on top of the head.
        for (x, rot) in [(CGFloat(0), CGFloat(0)), (-15, 0.30), (15, -0.30)] {
            let stripe = SKShapeNode(rect: CGRect(x: -3, y: -8, width: 6, height: 16), cornerRadius: 3)
            stripe.fillColor = Palette.furShadow
            stripe.strokeColor = .clear
            stripe.alpha = 0.85
            stripe.position = CGPoint(x: x, y: x == 0 ? 48 : 44)
            stripe.zRotation = rot
            stripe.zPosition = 0.1
            head.addChild(stripe)
        }

        let muzzle = SKShapeNode(ellipseOf: CGSize(width: 46, height: 30))
        muzzle.fillColor = Palette.cream
        muzzle.strokeColor = .clear
        muzzle.position = CGPoint(x: 0, y: -12)
        muzzle.zPosition = 0.05
        head.addChild(muzzle)

        buildEyes()

        let nose = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: -5.5, y: 2.5))
            p.addQuadCurve(to: CGPoint(x: 5.5, y: 2.5), control: CGPoint(x: 0, y: 5))
            p.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: 4.5, y: -2.5))
            p.addQuadCurve(to: CGPoint(x: -5.5, y: 2.5), control: CGPoint(x: -4.5, y: -2.5))
            return p
        }())
        nose.fillColor = Palette.pink
        nose.strokeColor = .clear
        nose.position = CGPoint(x: 0, y: -4)
        nose.zPosition = 0.15
        head.addChild(nose)

        let mouth = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: -8, y: 0))
            p.addQuadCurve(to: CGPoint(x: 0, y: 0.5), control: CGPoint(x: -4, y: -4.5))
            p.addQuadCurve(to: CGPoint(x: 8, y: 0), control: CGPoint(x: 4, y: -4.5))
            return p
        }())
        mouth.strokeColor = Palette.dark
        mouth.fillColor = .clear
        mouth.lineWidth = 2
        mouth.lineCap = .round
        mouth.position = CGPoint(x: 0, y: -12)
        mouth.zPosition = 0.15
        head.addChild(mouth)

        let whiskers = SKShapeNode(path: {
            let p = CGMutablePath()
            for side: CGFloat in [-1, 1] {
                p.move(to: CGPoint(x: side * 27, y: -4))
                p.addLine(to: CGPoint(x: side * 46, y: 0))
                p.move(to: CGPoint(x: side * 27, y: -11))
                p.addLine(to: CGPoint(x: side * 45, y: -14))
            }
            return p
        }())
        whiskers.strokeColor = Palette.dark.withAlphaComponent(0.45)
        whiskers.lineWidth = 1.5
        whiskers.lineCap = .round
        whiskers.zPosition = 0.18
        head.addChild(whiskers)

        for x: CGFloat in [-36, 36] {
            let blush = SKShapeNode(ellipseOf: CGSize(width: 12, height: 7))
            blush.fillColor = Palette.pink
            blush.strokeColor = .clear
            blush.alpha = 0.3
            blush.position = CGPoint(x: x, y: -2)
            blush.zPosition = 0.12
            head.addChild(blush)
        }
    }

    private func makeEar() -> SKShapeNode {
        let ear = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: -19, y: -2))
            p.addQuadCurve(to: CGPoint(x: 0, y: 34), control: CGPoint(x: -15, y: 24))
            p.addQuadCurve(to: CGPoint(x: 19, y: -2), control: CGPoint(x: 15, y: 24))
            p.closeSubpath()
            return p
        }())
        ear.fillColor = Palette.fur
        ear.strokeColor = .clear

        let inner = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: -10, y: 1))
            p.addQuadCurve(to: CGPoint(x: 0, y: 21), control: CGPoint(x: -8, y: 14))
            p.addQuadCurve(to: CGPoint(x: 10, y: 1), control: CGPoint(x: 8, y: 14))
            p.closeSubpath()
            return p
        }())
        inner.fillColor = Palette.pink
        inner.strokeColor = .clear
        inner.alpha = 0.75
        inner.position = CGPoint(x: 0, y: 2)
        ear.addChild(inner)
        return ear
    }

    private func buildEyes() {
        // All three eye variants live at head-local y=8 with pupils at x ±21,
        // as children of positioned group nodes so scale animations collapse
        // toward the eye line rather than the face centre.
        for group in [eyesOpen, eyesClosed, eyesDizzy] {
            group.position = CGPoint(x: 0, y: 8)
            group.zPosition = 0.2
            head.addChild(group)
        }

        for x: CGFloat in [-21, 21] {
            let eye = SKShapeNode(circleOfRadius: 7.5)
            eye.fillColor = Palette.dark
            eye.strokeColor = .clear
            eye.position = CGPoint(x: x, y: 0)
            let highlight = SKShapeNode(circleOfRadius: 2.4)
            highlight.fillColor = .white
            highlight.strokeColor = .clear
            highlight.position = CGPoint(x: 2.6, y: 2.6)
            eye.addChild(highlight)
            eyesOpen.addChild(eye)

            // Happy/sleeping closed eye: a soft downward arc "‿".
            let closed = SKShapeNode(path: {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -7, y: 2))
                p.addQuadCurve(to: CGPoint(x: 7, y: 2), control: CGPoint(x: 0, y: -6))
                return p
            }())
            closed.strokeColor = Palette.dark
            closed.fillColor = .clear
            closed.lineWidth = 3
            closed.lineCap = .round
            closed.position = CGPoint(x: x, y: 0)
            eyesClosed.addChild(closed)

            // Dizzy "×" eyes for the skip-spam easter egg.
            let cross = SKShapeNode(path: {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -5.5, y: -5.5))
                p.addLine(to: CGPoint(x: 5.5, y: 5.5))
                p.move(to: CGPoint(x: -5.5, y: 5.5))
                p.addLine(to: CGPoint(x: 5.5, y: -5.5))
                return p
            }())
            cross.strokeColor = Palette.dark
            cross.fillColor = .clear
            cross.lineWidth = 3
            cross.lineCap = .round
            cross.position = CGPoint(x: x, y: 0)
            eyesDizzy.addChild(cross)
        }
        eyesClosed.alpha = 0
        eyesDizzy.alpha = 0
    }

    private func buildEarphones() {
        for side: CGFloat in [-1, 1] {
            let bud = SKNode()
            bud.position = CGPoint(x: side * Layout.budOffset.x, y: Layout.budOffset.y)
            bud.zRotation = -side * 0.12
            bud.zPosition = 0.3

            let shell = SKShapeNode(circleOfRadius: 7)
            shell.fillColor = Palette.budWhite
            shell.strokeColor = Palette.budGray.withAlphaComponent(0.6)
            shell.lineWidth = 1
            bud.addChild(shell)

            let grille = SKShapeNode(circleOfRadius: 3)
            grille.fillColor = Palette.budGray
            grille.strokeColor = .clear
            bud.addChild(grille)

            let stem = SKShapeNode(rect: CGRect(x: -1.8, y: -14, width: 3.6, height: 11), cornerRadius: 1.8)
            stem.fillColor = Palette.budWhite
            stem.strokeColor = .clear
            stem.zPosition = -0.05
            bud.addChild(stem)

            head.addChild(bud)
            if side < 0 { budL = bud } else { budR = bud }
        }

        budCables.strokeColor = Palette.cableDefault
        budCables.fillColor = .clear
        budCables.lineWidth = 2.5
        budCables.lineCap = .round
        budCables.zPosition = 1.42
        addChild(budCables)

        let junctionStart = rootPoint(headLocal: Layout.junctionOffset)
        mainCable = CableNode(from: junctionStart, to: Layout.cableExit, slack: 1.26, pointCount: 9)
        mainCable.strokeColor = Palette.cableDefault
        mainCable.zPosition = 0.5
        addChild(mainCable)

        junctionBead.fillColor = Palette.budWhite
        junctionBead.strokeColor = .clear
        junctionBead.zPosition = 0.55
        junctionBead.position = junctionStart
        addChild(junctionBead)
    }

    private func buildTail() {
        tailRoot.position = CGPoint(x: 46, y: -80)
        tailRoot.zPosition = -0.5
        tailRoot.zRotation = 1.05
        addChild(tailRoot)

        let specs: [(length: CGFloat, width: CGFloat, color: NSColor)] = [
            (30, 15, Palette.fur),
            (24, 12, Palette.fur),
            (18, 9.5, Palette.cream)
        ]
        var parent: SKNode = tailRoot
        var previousLength: CGFloat = 0
        for spec in specs {
            let segment = SKShapeNode(rect: CGRect(x: 0, y: -spec.width / 2, width: spec.length, height: spec.width),
                                      cornerRadius: spec.width / 2)
            segment.fillColor = spec.color
            segment.strokeColor = .clear
            segment.position = CGPoint(x: max(0, previousLength - 4), y: 0)
            parent.addChild(segment)
            tailSegments.append(segment)
            parent = segment
            previousLength = spec.length
        }
    }

    private func buildZzz() {
        zzz.position = CGPoint(x: 48, y: 86)
        zzz.zPosition = 2
        zzz.alpha = 0
        for (offset, size) in [(CGPoint(x: 0, y: 0), CGFloat(16)), (CGPoint(x: 12, y: 14), CGFloat(11))] {
            let label = SKLabelNode(text: "z")
            label.fontName = "AvenirNext-Bold"
            label.fontSize = size
            label.fontColor = Palette.dark.withAlphaComponent(0.8)
            label.position = offset
            zzz.addChild(label)
        }
        addChild(zzz)
    }

    // MARK: - State

    func setState(_ newState: CharacterState, animated: Bool) {
        if case .vibing(let energy) = newState {
            energyTarget = CGFloat(max(0, min(1, energy)))
            // Repeated vibing states are just energy updates.
            if case .vibing = state {
                state = newState
                return
            }
        }
        let previous = state
        state = newState

        switch newState {
        case .sleeping:
            applySleepingPose(animated: animated)
        case .idle:
            applyAwakePose(animated: animated, from: previous)
            scheduleIdleEvents()
        case .vibing:
            applyAwakePose(animated: animated, from: previous)
            nextPawLick = .infinity
            nextBlink = clock + .random(in: 3...8)
            nextTailFlick = .infinity
        }
    }

    private func applySleepingPose(animated: Bool) {
        let duration = animated ? 0.9 : 0
        removeAction(forKey: "sway")
        head.removeAction(forKey: "bob")
        body.removeAction(forKey: "squash")
        body.removeAction(forKey: "breathe")
        resetLimbActions()

        nextBlink = .infinity
        nextTailFlick = .infinity
        nextPawLick = .infinity
        happyUntil = 0
        dizzyUntil = 0

        run(pose: [
            (head, .group([.move(to: Layout.headSleep, duration: duration),
                           .rotate(toAngle: 0.10, duration: duration)])),
            (earL, .rotate(toAngle: Layout.earLRest + Layout.earSleepExtra, duration: duration)),
            (earR, .rotate(toAngle: -(Layout.earLRest + Layout.earSleepExtra), duration: duration)),
            (self, .rotate(toAngle: 0, duration: duration))
        ], animated: animated)

        let breathe = SKAction.repeatForever(.sequence([
            .scale(to: 1.035, duration: 1.9),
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

    private func applyAwakePose(animated: Bool, from previous: CharacterState) {
        let duration = animated ? 0.6 : 0
        body.removeAction(forKey: "breathe")
        resetLimbActions()
        happyUntil = 0
        dizzyUntil = 0

        run(pose: [
            (head, .group([.move(to: Layout.headRest, duration: duration),
                           .rotate(toAngle: 0, duration: duration)])),
            (earL, .rotate(toAngle: Layout.earLRest, duration: duration)),
            (earR, .rotate(toAngle: -Layout.earLRest, duration: duration)),
            (self, .rotate(toAngle: 0, duration: duration))
        ], animated: animated)

        let breathe = SKAction.repeatForever(.sequence([
            .scale(to: 1.015, duration: 2.4),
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

    private func run(pose: [(SKNode, SKAction)], animated: Bool) {
        for (target, action) in pose {
            action.timingMode = .easeInEaseOut
            if animated {
                target.run(action, withKey: "pose")
            } else {
                target.removeAllActions()
                target.run(action)   // zero-duration actions apply immediately on next pass…
                applyImmediately(action, to: target)
            }
        }
    }

    /// Zero-duration SKActions still need a scene tick to take effect, which
    /// offscreen preview rendering doesn't get — so mirror the final values.
    private func applyImmediately(_ action: SKAction, to target: SKNode) {
        // The poses above only use move/rotate/group; replicate those.
        // (SKAction isn't introspectable, so poses are applied via the known
        // target/values below.)
        if target === head {
            head.position = isSleeping ? Layout.headSleep : Layout.headRest
            head.zRotation = isSleeping ? 0.10 : 0
        } else if target === earL {
            earL.zRotation = Layout.earLRest + (isSleeping ? Layout.earSleepExtra : 0)
        } else if target === earR {
            earR.zRotation = -(Layout.earLRest + (isSleeping ? Layout.earSleepExtra : 0))
        } else if target === self {
            zRotation = 0
        }
    }

    private func resetLimbActions() {
        pawL.removeAllActions()
        pawR.removeAllActions()
        pawL.position = CGPoint(x: -20, y: -38)
        pawR.position = CGPoint(x: 20, y: -38)
        pawL.zRotation = 0
        pawR.zRotation = 0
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
        let amplitude = (4 + 11 * energy) * punch
        let tilt = bobDirection * (0.05 + 0.10 * energy) * punch

        head.removeAction(forKey: "bob")
        let down = SKAction.group([
            .move(to: CGPoint(x: Layout.headRest.x, y: Layout.headRest.y - amplitude), duration: 0.07),
            .rotate(toAngle: tilt, duration: 0.07)
        ])
        down.timingMode = .easeOut
        let up = SKAction.group([
            .move(to: Layout.headRest, duration: 0.18),
            .rotate(toAngle: 0, duration: 0.18)
        ])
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
                let hop = 3 + 5 * energy
                let upHop = SKAction.moveBy(x: 0, y: hop, duration: 0.09)
                upHop.timingMode = .easeOut
                let downHop = SKAction.moveBy(x: 0, y: -hop, duration: 0.16)
                downHop.timingMode = .easeIn
                run(.sequence([upHop, downHop]), withKey: "bounce")
            }
            for (ear, sign) in [(earL, CGFloat(1)), (earR, CGFloat(-1))] {
                ear.removeAction(forKey: "earBounce")
                let flick = SKAction.sequence([
                    .rotate(toAngle: sign * (Layout.earLRest + 0.18), duration: 0.07),
                    .rotate(toAngle: sign * Layout.earLRest, duration: 0.18)
                ])
                ear.run(flick, withKey: "earBounce")
            }
        }

        mainCable.addImpulse(bobDirection * (40 + 90 * energy))
    }

    func onTrackChange() {
        if isSleeping {
            // Just a sleepy ear twitch — don't wake up for metadata.
            earTwitch(earR)
            return
        }
        for (ear, sign) in [(earL, CGFloat(1)), (earR, CGFloat(-1))] {
            ear.removeAction(forKey: "perk")
            let perk = SKAction.sequence([
                .group([.rotate(toAngle: sign * 0.04, duration: 0.12),
                        .scale(to: 1.12, duration: 0.12)]),
                .wait(forDuration: 0.35),
                .group([.rotate(toAngle: sign * Layout.earLRest, duration: 0.3),
                        .scale(to: 1.0, duration: 0.3)])
            ])
            perk.timingMode = .easeInEaseOut
            ear.run(perk, withKey: "perk")
        }
        head.removeAction(forKey: "bob")
        let lift = SKAction.sequence([
            .move(to: CGPoint(x: Layout.headRest.x, y: Layout.headRest.y + 5), duration: 0.12),
            .wait(forDuration: 0.3),
            .move(to: isSleeping ? Layout.headSleep : Layout.headRest, duration: 0.25)
        ])
        lift.timingMode = .easeInEaseOut
        head.run(lift, withKey: "bob")
    }

    func onSkipSpam() {
        guard !isSleeping else { return }
        dizzyUntil = clock + 1.6
        removeAction(forKey: "purr")
        let wobble = SKAction.sequence([
            .rotate(toAngle: 0.16, duration: 0.12),
            .rotate(toAngle: -0.13, duration: 0.16),
            .rotate(toAngle: 0.08, duration: 0.16),
            .rotate(toAngle: -0.04, duration: 0.16),
            .rotate(toAngle: 0, duration: 0.2)
        ])
        wobble.timingMode = .easeInEaseOut
        run(wobble, withKey: "purr")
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
                wiggles.append(.rotate(toAngle: (i % 2 == 0 ? 0.05 : -0.05), duration: 0.07))
            }
            wiggles.append(.rotate(toAngle: 0, duration: 0.1))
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
        let cableColor = mix(color, with: .white, amount: 0.45)
        mainCable.strokeColor = cableColor
        budCables.strokeColor = cableColor
        glow.fillColor = color.withAlphaComponent(0.15)
        if glow.alpha == 0 {
            glow.run(.fadeAlpha(to: 1, duration: 0.8))
        }
    }

    private func earTwitch(_ ear: SKShapeNode) {
        let base = ear === earL ? 1.0 : -1.0
        let rest = CGFloat(base) * (Layout.earLRest + (isSleeping ? Layout.earSleepExtra : 0))
        ear.removeAction(forKey: "twitch")
        ear.run(.sequence([
            .rotate(toAngle: rest + CGFloat(base) * 0.14, duration: 0.07),
            .rotate(toAngle: rest, duration: 0.12),
            .rotate(toAngle: rest + CGFloat(base) * 0.07, duration: 0.07),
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
                let sway = SKAction.repeatForever(.sequence([
                    .rotate(toAngle: 0.03, duration: 1.3),
                    .rotate(toAngle: -0.03, duration: 1.3)
                ]))
                sway.timingMode = .easeInEaseOut
                run(sway, withKey: "sway")
            }
        } else {
            removeAction(forKey: "sway")
            run(.rotate(toAngle: 0, duration: 0.3))
        }
    }

    private var bandEyeScale: CGFloat {
        guard isVibing else { return 1 }
        switch band {
        case .chill: return 0.55    // half-lidded, lost in the music
        case .groove: return 1.0
        case .hype: return 1.06
        }
    }

    private func updateEyes() {
        let closed = isSleeping || happyUntil > clock
        let dizzy = !closed && dizzyUntil > clock
        eyesClosed.alpha = closed ? 1 : 0
        eyesDizzy.alpha = dizzy ? 1 : 0
        eyesOpen.alpha = (closed || dizzy) ? 0 : 1
        if eyesOpen.alpha > 0, eyesOpen.action(forKey: "blink") == nil {
            let target = bandEyeScale
            eyesOpen.yScale += (target - eyesOpen.yScale) * 0.12
        }
    }

    private func updateTail(dt: CGFloat) {
        let speed: CGFloat
        let amplitude: CGFloat
        switch state {
        case .sleeping:
            speed = 0.5
            amplitude = 0.02
        case .idle:
            speed = 1.1 + tailFlickBoost * 5
            amplitude = 0.08 + tailFlickBoost * 0.4
        case .vibing:
            speed = 1.5 + 6 * energySmoothed
            amplitude = 0.12 + 0.26 * energySmoothed
        }
        tailFlickBoost = max(0, tailFlickBoost - dt * 0.8)
        tailPhase += dt * speed

        let curlTarget: CGFloat = isSleeping ? 1 : 0
        tailCurl += (curlTarget - tailCurl) * min(1, dt * 2.5)

        // Free pose: tail up-right with a travelling sine wave.
        // Curled pose: wrapped low around the front paws.
        let rootFree = 1.05 + sin(tailPhase) * amplitude
        let rootCurl: CGFloat = 2.35
        tailRoot.zRotation = rootFree * (1 - tailCurl) + rootCurl * tailCurl

        let segmentCurls: [CGFloat] = [0.85, 0.95]
        for (index, segment) in tailSegments.dropFirst().enumerated() {
            let wave = sin(tailPhase - CGFloat(index + 1) * 0.55) * amplitude * (0.9 - CGFloat(index) * 0.15)
            segment.zRotation = wave * (1 - tailCurl) + segmentCurls[index] * tailCurl
        }
    }

    private var lastBudCableJunction = CGPoint(x: CGFloat.infinity, y: CGFloat.infinity)

    private func updateCable(dt: TimeInterval) {
        let junction = rootPoint(headLocal: Layout.junctionOffset)
        mainCable.startAnchor = junction
        mainCable.endAnchor = Layout.cableExit
        mainCable.step(deltaTime: dt)
        junctionBead.position = junction

        // Bud cables only depend on the head transform — skip the (relatively
        // expensive) path re-tessellation when the head hasn't moved.
        let junctionDelta = hypot(junction.x - lastBudCableJunction.x, junction.y - lastBudCableJunction.y)
        guard junctionDelta > 0.05 else { return }
        lastBudCableJunction = junction

        let leftStart = rootPoint(headLocal: CGPoint(x: -Layout.budCableStart.x, y: Layout.budCableStart.y))
        let rightStart = rootPoint(headLocal: Layout.budCableStart)
        let path = CGMutablePath()
        for start in [leftStart, rightStart] {
            path.move(to: start)
            let mid = CGPoint(x: (start.x + junction.x) / 2, y: (start.y + junction.y) / 2 - 10)
            path.addQuadCurve(to: junction, control: mid)
        }
        budCables.path = path
    }

    private func updateScheduledEvents() {
        guard !isSleeping else { return }

        if clock >= nextBlink {
            nextBlink = clock + .random(in: isVibing ? 3...8 : 2.5...5.5)
            if eyesOpen.alpha > 0 {
                let blink = SKAction.sequence([
                    .scaleY(to: 0.08, duration: 0.06),
                    .scaleY(to: bandEyeScale, duration: 0.09)
                ])
                eyesOpen.run(blink, withKey: "blink")
            }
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
        let rest = CGPoint(x: 20, y: -38)
        let raised = CGPoint(x: 14, y: -8)
        var sequence: [SKAction] = [
            .group([.move(to: raised, duration: 0.3), .rotate(toAngle: 0.55, duration: 0.3)])
        ]
        for _ in 0..<3 {
            sequence.append(.moveBy(x: 0, y: 5, duration: 0.16))
            sequence.append(.moveBy(x: 0, y: -5, duration: 0.16))
        }
        sequence.append(.wait(forDuration: 0.1))
        sequence.append(.group([.move(to: rest, duration: 0.35), .rotate(toAngle: 0, duration: 0.35)]))
        let lick = SKAction.sequence(sequence)
        lick.timingMode = .easeInEaseOut
        pawR.run(lick, withKey: "lick")

        head.removeAction(forKey: "bob")
        let tilt = SKAction.sequence([
            .group([.rotate(toAngle: -0.14, duration: 0.3),
                    .move(to: CGPoint(x: 2, y: Layout.headRest.y - 4), duration: 0.3)]),
            .wait(forDuration: 1.1),
            .group([.rotate(toAngle: 0, duration: 0.35),
                    .move(to: Layout.headRest, duration: 0.35)])
        ])
        tilt.timingMode = .easeInEaseOut
        head.run(tilt, withKey: "bob")
    }

    // MARK: - Helpers

    /// Converts a head-local point into root space, honouring the head's
    /// current bob offset and tilt.
    private func rootPoint(headLocal point: CGPoint) -> CGPoint {
        let c = cos(head.zRotation)
        let s = sin(head.zRotation)
        return CGPoint(x: head.position.x + point.x * c - point.y * s,
                       y: head.position.y + point.x * s + point.y * c)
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
