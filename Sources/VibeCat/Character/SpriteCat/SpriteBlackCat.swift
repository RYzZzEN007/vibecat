import SpriteKit

/// Artist-made sprite-sheet cat (the pack in assets/catpack). The engine
/// contract is unchanged — this is a rendering-layer swap from the
/// code-drawn characters. Beat feel comes from a whole-node bob/squash
/// layered on top of the artist frames, with the loop's frame rate scaled
/// by musical energy.
final class SpriteBlackCat: SKNode, Character {

    /// Display scale: 64px frames at 3× = 192pt on screen.
    private static let displayScale: CGFloat = 3

    // MARK: - Nodes

    private let glow = SKShapeNode(circleOfRadius: 70)
    private let catSprite: SKSpriteNode
    private let headphones = SKNode()
    private var cupLeft = SKSpriteNode()
    private var cupRight = SKSpriteNode()
    private let notes = SKNode()
    private let zzz = SKNode()

    private var library: SpriteSheetLibrary
    private var noteTextures: [SKTexture] = []
    private var heartTexture: SKTexture!
    private var accent = NSColor(red: 0.88, green: 0.88, blue: 0.88, alpha: 1)

    // MARK: - Frame animator (manual, driven from update())

    private struct Animator {
        var frames: [SKTexture] = []
        var fps: Double = 6
        var loops = true
        var index = 0
        var accumulated: TimeInterval = 0
        var completion: (() -> Void)?
    }
    private var animator = Animator()
    private var playingOneShot = false

    // MARK: - Behaviour state

    private(set) var state: CharacterState = .idle
    private var isSleeping: Bool { if case .sleeping = state { return true }; return false }
    private var isVibing: Bool { if case .vibing = state { return true }; return false }

    private var energyTarget: CGFloat = 0
    private var energySmoothed: CGFloat = 0
    private var bobDirection: CGFloat = 1
    private var nextIdleQuirk: TimeInterval = .infinity
    private var hoverBoostUntil: TimeInterval = 0
    private var lastHoverReact: TimeInterval = 0
    private var beatCount = 0
    private var clock: TimeInterval = 0

    // Companion-mode state.
    private enum Facing { case front, left, right }
    private var facing: Facing = .front
    private var cursorPoint: CGPoint?
    private var kneading = false
    private var kneadIntensity: Float = 0
    private var overheatedUntil: TimeInterval = 0
    private var dragVelocity = CGVector.zero
    private var dragFlipCount = 0
    private var lastDragSign: CGFloat = 0
    private var lastDragFlipAt: TimeInterval = 0
    private var thinkingAlong = false

    // MARK: - Character conformance

    var node: SKNode { self }

    let hitBounds = CGRect(x: -56, y: -74, width: 112, height: 136)

    var preferredFPS: Int {
        switch state {
        case .sleeping: return 8
        case .idle: return 12
        case .vibing: return 60
        }
    }

    // MARK: - Init

    /// Returns nil when the sprite pack isn't installed.
    static func makeIfAvailable(variant: FurVariant) -> SpriteBlackCat? {
        guard let url = SpriteSheetLibrary.locateSheet(for: variant),
              let library = SpriteSheetLibrary(sheetURL: url) else { return nil }
        return SpriteBlackCat(library: library)
    }

    private init(library: SpriteSheetLibrary) {
        self.library = library
        // Never set .size after scaling — assigning size overrides the
        // scaled render size while children still inherit the node scale.
        catSprite = SKSpriteNode(texture: library.frames(.tailWagSitFront).first)
        catSprite.setScale(Self.displayScale)
        super.init()

        glow.fillColor = accent.withAlphaComponent(0.15)
        glow.strokeColor = .clear
        glow.position = CGPoint(x: 0, y: -10)
        glow.zPosition = -2
        glow.blendMode = .add
        glow.alpha = 0
        addChild(glow)

        catSprite.zPosition = 0
        addChild(catSprite)

        buildHeadphones()
        buildParticleTextures()
        buildZzz()

        notes.zPosition = 2
        addChild(notes)

        setState(.idle, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SpriteBlackCat does not support NSCoding")
    }

    // MARK: - Fur variants

    func applyVariant(_ variant: FurVariant) {
        guard let url = SpriteSheetLibrary.locateSheet(for: variant),
              let newLibrary = SpriteSheetLibrary(sheetURL: url) else {
            Log.error("Fur variant sheet missing: \(variant.rawValue)")
            return
        }
        library = newLibrary
        playingOneShot = false
        setState(state, animated: false)   // re-resolve current loop on the new sheet
    }

    // MARK: - Overlay construction (pixel-density matched to the sheet)

    /// Headphone band + cups drawn on a 64px-equivalent grid so they look
    /// native to the sprites. Child of the cat sprite: coordinates are in
    /// sheet pixels (head anchors from docs/animation-map.json).
    private func buildHeadphones() {
        let bandColor = NSColor(red: 0.22, green: 0.22, blue: 0.26, alpha: 1)

        let band = PixelCanvas(width: 25, height: 11)
        for step in 0...48 {
            let angle = CGFloat.pi * CGFloat(step) / 48
            let x = Int((12 + 11.2 * cos(angle)).rounded())
            let y = Int((9.5 - 8.4 * sin(angle)).rounded())
            band.fillRect(x, y, 2, 2, bandColor)
        }
        let bandSprite = SKSpriteNode(texture: band.texture())
        bandSprite.position = CGPoint(x: 1, y: 13)
        headphones.addChild(bandSprite)

        func makeCup() -> SKSpriteNode {
            let c = PixelCanvas(width: 5, height: 6)
            c.fillRect(0, 0, 5, 6, NSColor.white)
            for (x, y) in [(0, 0), (4, 0), (0, 5), (4, 5)] { c.clear(x, y) }
            let cup = SKSpriteNode(texture: c.texture())
            cup.colorBlendFactor = 0.55
            cup.color = accent
            return cup
        }
        cupLeft = makeCup()
        cupLeft.position = CGPoint(x: -10, y: 7)
        cupRight = makeCup()
        cupRight.position = CGPoint(x: 12, y: 7)
        headphones.addChild(cupLeft)
        headphones.addChild(cupRight)

        headphones.zPosition = 0.5
        headphones.setScale(0)   // pops in when music starts
        headphones.alpha = 0
        catSprite.addChild(headphones)
    }

    private func buildParticleTextures() {
        let noteColor = NSColor.white   // tinted per-spawn with the accent

        let single = PixelCanvas(width: 6, height: 9)
        single.fillRect(3, 0, 2, 7, noteColor)          // stem
        single.fillRect(4, 0, 2, 2, noteColor)          // flag
        single.fillRect(1, 6, 3, 3, noteColor)          // head
        noteTextures.append(single.texture())

        let double = PixelCanvas(width: 9, height: 9)
        double.fillRect(1, 0, 7, 2, noteColor)          // beam
        double.fillRect(1, 0, 2, 7, noteColor)
        double.fillRect(6, 0, 2, 7, noteColor)
        double.fillRect(0, 6, 3, 3, noteColor)
        double.fillRect(5, 6, 3, 3, noteColor)
        noteTextures.append(double.texture())

        let heart = PixelCanvas(width: 7, height: 6)
        let pink = NSColor(red: 0.95, green: 0.5, blue: 0.58, alpha: 1)
        heart.fillRect(1, 0, 2, 2, pink)
        heart.fillRect(4, 0, 2, 2, pink)
        heart.fillRect(0, 1, 7, 2, pink)
        heart.fillRect(1, 3, 5, 1, pink)
        heart.fillRect(2, 4, 3, 1, pink)
        heart.fillRect(3, 5, 1, 1, pink)
        heartTexture = heart.texture()
    }

    private func buildZzz() {
        let c = PixelCanvas(width: 5, height: 5)
        let gray = NSColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1)
        c.fillRect(0, 0, 5, 1, gray)
        c.set(3, 1, gray)
        c.set(2, 2, gray)
        c.set(1, 3, gray)
        c.fillRect(0, 4, 5, 1, gray)
        let texture = c.texture()

        zzz.position = CGPoint(x: 46, y: 60)
        zzz.zPosition = 2
        zzz.alpha = 0
        for (offset, scale) in [(CGPoint.zero, CGFloat(3)), (CGPoint(x: 12, y: 12), CGFloat(2))] {
            let z = SKSpriteNode(texture: texture)
            z.setScale(scale)
            z.position = offset
            zzz.addChild(z)
        }
        addChild(zzz)
    }

    // MARK: - Animation control

    private func play(_ animation: CatAnimation, fps: Double, loops: Bool = true,
                      repeats: Int = 1, completion: (() -> Void)? = nil) {
        var frames = library.frames(animation)
        if repeats > 1 {
            frames = Array(Array(repeating: frames, count: repeats).joined())
        }
        animator = Animator(frames: frames, fps: fps, loops: loops,
                            index: 0, accumulated: 0, completion: completion)
        playingOneShot = !loops
        if let first = frames.first {
            catSprite.texture = first
        }
    }

    /// One-shot that returns to the state's base loop when finished.
    private func playQuirk(_ animation: CatAnimation, fps: Double, repeats: Int = 1) {
        play(animation, fps: fps, loops: false, repeats: repeats) { [weak self] in
            self?.playBaseLoop()
        }
    }

    private func playBaseLoop() {
        playingOneShot = false
        switch state {
        case .sleeping:
            play(.sleepCurledLeft, fps: 1.4)
        case .idle:
            if kneading, overheatedUntil < clock {
                // Kneading: alternate left/right paw presses, speed follows
                // the typing rate.
                let frames = library.frames(.pawSwipeLeftSitFront) + library.frames(.pawSwipeRightSitFront)
                animator = Animator(frames: frames, fps: 6 + 8 * Double(kneadIntensity),
                                    loops: true, index: 0, accumulated: 0, completion: nil)
                if let first = frames.first { catSprite.texture = first }
            } else {
                switch facing {
                case .front: play(.tailWagSitFront, fps: idleFrameRate)
                case .left: play(.tailWagSitLeft, fps: idleFrameRate)
                case .right: play(.tailWagSitRight, fps: idleFrameRate)
                }
            }
        case .vibing:
            play(.tailWagSitFront, fps: vibingFrameRate)
        }
    }

    private var idleFrameRate: Double {
        thinkingAlong ? 3.5 : 5
    }

    /// Loop frame rate rides the music's energy — the artist frames dance
    /// faster as the track heats up.
    private var vibingFrameRate: Double {
        5 + 9 * Double(energySmoothed)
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
        let wasVibing = isVibing
        state = newState

        switch newState {
        case .sleeping:
            nextIdleQuirk = .infinity
            zzz.removeAllActions()
            zzz.run(animated ? .fadeAlpha(to: 1, duration: 1.2) : .fadeAlpha(to: 1, duration: 0))
            zzz.run(.repeatForever(.sequence([
                .group([.moveBy(x: 3, y: 7, duration: 1.6), .fadeAlpha(to: 0.35, duration: 1.6)]),
                .group([.moveBy(x: -3, y: -7, duration: 0.01), .fadeAlpha(to: 1, duration: 0.6)])
            ])), withKey: "float")
            if animated {
                // Lie down first, then settle into the curled sleep loop.
                play(.lieDownSleep, fps: 7, loops: false) { [weak self] in
                    self?.playBaseLoop()
                }
            } else {
                playBaseLoop()
            }
        case .idle:
            zzz.removeAction(forKey: "float")
            zzz.run(.fadeAlpha(to: 0, duration: animated ? 0.4 : 0))
            nextIdleQuirk = clock + .random(in: 6...14)
            playBaseLoop()
        case .vibing:
            zzz.removeAction(forKey: "float")
            zzz.run(.fadeAlpha(to: 0, duration: animated ? 0.4 : 0))
            nextIdleQuirk = .infinity
            playBaseLoop()
        }

        setHeadphonesVisible(isVibing, animated: animated && isVibing != wasVibing)
    }

    /// Headphones pop on when the music starts and vanish otherwise, which
    /// also sidesteps anchoring them across sleeping/lying poses.
    private func setHeadphonesVisible(_ visible: Bool, animated: Bool) {
        headphones.removeAllActions()
        if visible {
            headphones.alpha = 1
            if animated {
                headphones.setScale(0)
                let pop = SKAction.sequence([
                    .scale(to: 1.15, duration: 0.12),
                    .scale(to: 1.0, duration: 0.1)
                ])
                pop.timingMode = .easeOut
                headphones.run(pop)
            } else {
                headphones.setScale(1)
            }
        } else {
            if animated {
                headphones.run(.sequence([.scale(to: 0, duration: 0.15), .fadeAlpha(to: 0, duration: 0)]))
            } else {
                headphones.setScale(0)
                headphones.alpha = 0
            }
        }
    }

    // MARK: - Events

    func onBeat(strength: Float) {
        guard isVibing else { return }
        beatCount += 1
        bobDirection *= -1
        let energy = energySmoothed
        let punch = CGFloat(0.7 + 0.3 * max(0, min(1, strength)))

        // Whole-node bob + squash on top of the artist frames.
        let dip = (3 + 7 * energy) * punch
        catSprite.removeAction(forKey: "bob")
        let down = SKAction.group([
            .moveBy(x: bobDirection * 2, y: -dip, duration: 0.07),
            .scaleY(to: Self.displayScale * (1 - 0.05 * energy * punch), duration: 0.07)
        ])
        down.timingMode = .easeOut
        let up = SKAction.group([
            .move(to: .zero, duration: 0.18),
            .scaleY(to: Self.displayScale, duration: 0.18)
        ])
        up.timingMode = .easeInEaseOut
        catSprite.run(.sequence([down, up]), withKey: "bob")

        // Kick the loop to its next frame right on the beat.
        animator.accumulated = 1.0 / animator.fps

        // Music notes: every beat when energetic, every other beat when calm.
        if energy > 0.25 || beatCount % 2 == 0 {
            spawnNote(energy: energy)
        }
    }

    private func spawnNote(energy: CGFloat) {
        guard notes.children.count < 8, let texture = noteTextures.randomElement() else { return }
        let note = SKSpriteNode(texture: texture)
        note.setScale(2.4)
        note.color = accent
        note.colorBlendFactor = 0.85
        note.position = CGPoint(x: .random(in: -50...50), y: CGFloat.random(in: 8...30))
        note.alpha = 0
        notes.addChild(note)

        let rise = 50 + 40 * energy
        let duration = TimeInterval(2.0 - 0.6 * energy)
        let sway = SKAction.sequence([
            .moveBy(x: 8, y: rise / 3, duration: duration / 3),
            .moveBy(x: -10, y: rise / 3, duration: duration / 3),
            .moveBy(x: 8, y: rise / 3, duration: duration / 3)
        ])
        sway.timingMode = .easeOut
        note.run(.sequence([
            .group([sway,
                    .sequence([.fadeAlpha(to: 0.95, duration: 0.15),
                               .wait(forDuration: duration * 0.5),
                               .fadeAlpha(to: 0, duration: duration * 0.35)])]),
            .removeFromParent()
        ]))
    }

    func onTrackChange() {
        guard !isSleeping, !playingOneShot else { return }
        playQuirk(.meowSit, fps: 6)
    }

    func onSkipSpam() {
        guard !isSleeping else { return }
        playQuirk(.hissLeft, fps: 5, repeats: 3)
        catSprite.removeAction(forKey: "judder")
        var judder: [SKAction] = []
        for i in 0..<5 {
            judder.append(.moveBy(x: (i % 2 == 0 ? 3 : -3), y: 0, duration: 0.08))
        }
        judder.append(.move(to: .zero, duration: 0.1))
        catSprite.run(.sequence(judder), withKey: "judder")
    }

    func onPet(_ gesture: PetGesture) {
        switch gesture {
        case .hover:
            guard clock - lastHoverReact > 1.5, !isSleeping else { return }
            lastHoverReact = clock
            hoverBoostUntil = clock + 2   // tail wags faster while adored
        case .click:
            guard !isSleeping else { return }
            if !playingOneShot {
                playQuirk(.lickSitFront, fps: 8)
            }
            for delay in [0.0, 0.25] {
                let heart = SKSpriteNode(texture: heartTexture)
                heart.setScale(2.2)
                heart.position = CGPoint(x: .random(in: -20...28), y: 40)
                heart.alpha = 0
                notes.addChild(heart)
                heart.run(.sequence([
                    .wait(forDuration: delay),
                    .group([.moveBy(x: .random(in: -8...8), y: 40, duration: 1.1),
                            .sequence([.fadeAlpha(to: 1, duration: 0.12),
                                       .wait(forDuration: 0.5),
                                       .fadeAlpha(to: 0, duration: 0.45)])]),
                    .removeFromParent()
                ]))
            }
        }
    }

    func onDropped() {
        catSprite.removeAction(forKey: "bob")
        let land = SKAction.sequence([
            .group([.scaleX(to: Self.displayScale * 1.1, duration: 0.08),
                    .scaleY(to: Self.displayScale * 0.86, duration: 0.08)]),
            .group([.scaleX(to: Self.displayScale * 0.97, duration: 0.12),
                    .scaleY(to: Self.displayScale * 1.05, duration: 0.12)]),
            .group([.scaleX(to: Self.displayScale, duration: 0.15),
                    .scaleY(to: Self.displayScale, duration: 0.15)])
        ])
        land.timingMode = .easeInEaseOut
        catSprite.run(land, withKey: "bob")
    }

    func setAccentColor(_ color: NSColor) {
        accent = color
        cupLeft.color = color
        cupRight.color = color
        glow.fillColor = color.withAlphaComponent(0.16)
        if glow.alpha == 0 {
            glow.run(.fadeAlpha(to: 1, duration: 0.8))
        }
    }

    // MARK: - Per-frame update

    func update(deltaTime: TimeInterval, currentTime: TimeInterval) {
        clock = currentTime
        let dt = CGFloat(deltaTime)
        energySmoothed += (energyTarget - energySmoothed) * min(1, dt * 3)

        advanceAnimator(deltaTime: deltaTime)
        scheduleQuirks()
    }

    private func advanceAnimator(deltaTime: TimeInterval) {
        guard animator.frames.count > 1 else { return }

        // Live frame-rate coupling to the music.
        if isVibing, !playingOneShot {
            animator.fps = vibingFrameRate
        } else if case .idle = state, !playingOneShot {
            animator.fps = hoverBoostUntil > clock ? 10 : 5
        }

        animator.accumulated += deltaTime
        let frameDuration = 1.0 / animator.fps
        while animator.accumulated >= frameDuration {
            animator.accumulated -= frameDuration
            if animator.index + 1 < animator.frames.count {
                animator.index += 1
            } else if animator.loops {
                animator.index = 0
            } else {
                let completion = animator.completion
                animator.completion = nil
                completion?()
                break
            }
            catSprite.texture = animator.frames[animator.index]
        }
    }

    // MARK: - Companion-mode hooks

    func setCursorPosition(_ position: CGPoint?) {
        cursorPoint = position
    }

    func setKneading(active: Bool, intensity: Float) {
        kneadIntensity = intensity
        guard active != kneading else { return }
        kneading = active
        if !playingOneShot, case .idle = state {
            playBaseLoop()
        }
    }

    func onTypingBurst() {
        guard !isSleeping else { return }
        if isVibing {
            // Music stays the star: just a quick double-shimmy acknowledgment.
            catSprite.removeAction(forKey: "judder")
            catSprite.run(.sequence([
                .moveBy(x: 4, y: 0, duration: 0.06), .moveBy(x: -8, y: 0, duration: 0.08),
                .moveBy(x: 4, y: 0, duration: 0.06)
            ]), withKey: "judder")
            return
        }
        // Comic overheat: ruffled hiss, then a recovering yawn.
        overheatedUntil = clock + 3
        play(.hissLeft, fps: 5, loops: false, repeats: 2) { [weak self] in
            guard let self else { return }
            self.playQuirk(.yawnSit, fps: 7)
        }
        catSprite.removeAction(forKey: "judder")
        var judder: [SKAction] = []
        for i in 0..<6 {
            judder.append(.moveBy(x: (i % 2 == 0 ? 3 : -3), y: 0, duration: 0.06))
        }
        judder.append(.move(to: .zero, duration: 0.08))
        catSprite.run(.sequence(judder), withKey: "judder")
    }

    func onCursorHunt() {
        guard case .idle = state, !playingOneShot else { return }
        // Pounce-ready: crouch wiggle, eyes on the cursor, then a swipe.
        let side: CatAnimation = (cursorPoint?.x ?? 0) < 0 ? .pawSwipeLeftSitFront : .pawSwipeRightSitFront
        catSprite.removeAction(forKey: "wiggle")
        let wiggle = SKAction.sequence([
            .scaleY(to: Self.displayScale * 0.94, duration: 0.16),
            .scaleY(to: Self.displayScale * 0.97, duration: 0.12),
            .scaleY(to: Self.displayScale * 0.94, duration: 0.12),
            .scaleY(to: Self.displayScale, duration: 0.14)
        ])
        catSprite.run(wiggle, withKey: "wiggle")
        playQuirk(side, fps: 12)
    }

    func setDragVelocity(_ velocity: CGVector) {
        let time = clock
        if velocity == .zero {
            dragVelocity = .zero
            dragFlipCount = 0
            catSprite.removeAction(forKey: "mochi")
            catSprite.run(.group([
                .rotate(toAngle: 0, duration: 0.18),
                .scaleX(to: Self.displayScale, duration: 0.18),
                .scaleY(to: Self.displayScale, duration: 0.18)
            ]), withKey: "mochi")
            return
        }
        dragVelocity = velocity

        // Shake detection: rapid horizontal direction flips.
        let sign: CGFloat = velocity.dx > 0 ? 1 : -1
        if sign != lastDragSign, abs(velocity.dx) > 250 {
            if time - lastDragFlipAt > 0.8 { dragFlipCount = 0 }
            lastDragFlipAt = time
            dragFlipCount += 1
            lastDragSign = sign
            if dragFlipCount >= 3 {
                dragFlipCount = 0
                catSprite.removeAction(forKey: "wiggle")
                catSprite.run(.sequence([
                    .rotate(toAngle: 0.14, duration: 0.08),
                    .rotate(toAngle: -0.12, duration: 0.1),
                    .rotate(toAngle: 0.07, duration: 0.1),
                    .rotate(toAngle: 0, duration: 0.12)
                ]), withKey: "wiggle")
            }
        }
    }

    func setThinkingAlong(_ active: Bool) {
        guard active != thinkingAlong else { return }
        thinkingAlong = active
        if case .idle = state, !playingOneShot {
            playBaseLoop()
        }
    }

    func onStretch() {
        guard !isSleeping, !playingOneShot else { return }
        // The pack's stretched-out lying frames (tail end of the lie-down
        // row), plus an exaggerated horizontal stretch for comedy.
        let all = library.frames(.lieDownSleep)
        guard all.count >= 14 else { return }
        let stretchFrames = Array(all[9...13]) + Array(all[9...13].reversed())
        animator = Animator(frames: stretchFrames, fps: 6, loops: false,
                            index: 0, accumulated: 0, completion: { [weak self] in
            self?.playBaseLoop()
        })
        playingOneShot = true
        if let first = stretchFrames.first { catSprite.texture = first }

        catSprite.removeAction(forKey: "wiggle")
        catSprite.run(.sequence([
            .group([.scaleX(to: Self.displayScale * 1.14, duration: 0.6),
                    .scaleY(to: Self.displayScale * 0.94, duration: 0.6)]),
            .wait(forDuration: 0.7),
            .group([.scaleX(to: Self.displayScale, duration: 0.4),
                    .scaleY(to: Self.displayScale, duration: 0.4)])
        ]), withKey: "wiggle")
    }

    func onCelebrate() {
        guard !isSleeping else { return }
        playQuirk(.jumpBack, fps: 9)
        removeAction(forKey: "hop")
        let hop = SKAction.sequence([
            .moveBy(x: 0, y: 14, duration: 0.14),
            .moveBy(x: 0, y: -14, duration: 0.18)
        ])
        hop.timingMode = .easeOut
        run(.sequence([hop, hop]), withKey: "hop")
    }

    // MARK: - Quirk scheduling

    private func scheduleQuirks() {
        // Mochi stretch follows the live drag velocity every frame.
        if dragVelocity != .zero {
            let stretch = min(0.14, abs(dragVelocity.dx) / 3500)
            let lean = max(-0.12, min(0.12, dragVelocity.dx / 4500))
            catSprite.xScale = Self.displayScale * (1 + stretch)
            catSprite.yScale = Self.displayScale * (1 - stretch * 0.7)
            catSprite.zRotation = -lean
        }

        // Face the cursor while idle (composes with everything awake;
        // kneading keeps the front-facing paws).
        if case .idle = state, !kneading {
            let newFacing: Facing
            if let cursor = cursorPoint, abs(cursor.x) > 60, abs(cursor.x) < 500 {
                newFacing = cursor.x < 0 ? .left : .right
            } else {
                newFacing = .front
            }
            if newFacing != facing {
                facing = newFacing
                if !playingOneShot { playBaseLoop() }
            }
        }

        guard case .idle = state, !playingOneShot, clock >= nextIdleQuirk else { return }
        nextIdleQuirk = clock + .random(in: 8...20)
        let quirks: [(CatAnimation, Double)] = [
            (.lickSitFront, 8), (.scratchSitLeft, 8), (.scratchSitRight, 8),
            (.meowSit, 6), (.yawnSit, 7), (.tailWagSitLeft, 6), (.tailWagSitRight, 6)
        ]
        if let pick = quirks.randomElement() {
            playQuirk(pick.0, fps: pick.1)
        }
    }
}
