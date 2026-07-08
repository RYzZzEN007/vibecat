import SpriteKit

/// Lets the engine throttle rendering without knowing about windows.
protocol RenderControlling: AnyObject {
    func setPreferredFPS(_ fps: Int)
    func setRenderingPaused(_ paused: Bool)
}

/// Owns the SpriteKit scene and translates playback/audio/user events into
/// character behaviour. Knows nothing about the concrete character.
final class CharacterEngine: NSObject, SKSceneDelegate {
    let scene: SKScene
    let character: Character

    weak var renderControl: RenderControlling? {
        didSet { pushPreferredFPS() }
    }

    private(set) var state: CharacterState = .idle
    private var energy: Float = 0
    private var lastUpdateTime: TimeInterval?
    private var recentTrackChanges: [TimeInterval] = []

    private let bubble = SpeechBubbleNode()
    private let timerChip = SKLabelNode(fontNamed: "Menlo-Bold")
    private var napping = false
    private var lastPlayback: PlaybackState = .closed
    private var agentThinking = false
    private var pomodoroFocus = false

    init(character: Character, sceneSize: CGSize) {
        self.character = character
        scene = SKScene(size: sceneSize)
        scene.backgroundColor = .clear
        character.node.position = CGPoint(x: sceneSize.width / 2, y: sceneSize.height / 2 - 6)
        scene.addChild(character.node)

        bubble.position = CGPoint(x: sceneSize.width / 2, y: sceneSize.height - 22)
        scene.addChild(bubble)

        timerChip.fontSize = 11
        timerChip.fontColor = NSColor(red: 0.95, green: 0.95, blue: 0.95, alpha: 1)
        timerChip.position = CGPoint(x: 34, y: 18)
        timerChip.zPosition = 50
        timerChip.alpha = 0
        scene.addChild(timerChip)

        super.init()
        scene.delegate = self
    }

    // MARK: - Companion overlays & care

    var isBubbleVisible: Bool { bubble.isShowing }

    func showBubble(_ text: String, duration: TimeInterval) {
        bubble.show(text, duration: duration, sceneWidth: scene.size.width)
    }

    func dismissBubble() {
        bubble.dismiss()
    }

    /// Idle-away nap: sleeps even though Spotify is merely paused/open.
    func setNapping(_ value: Bool) {
        guard napping != value else { return }
        napping = value
        apply(playback: lastPlayback)
    }

    func stretchReminder() {
        guard !isSleepingState else { return }
        character.onStretch()
    }

    func celebrate() {
        character.onCelebrate()
    }

    func setAgentThinking(_ active: Bool) {
        agentThinking = active
        character.setThinkingAlong(agentThinking || pomodoroFocus)
    }

    func setPomodoroFocus(_ active: Bool) {
        pomodoroFocus = active
        character.setThinkingAlong(agentThinking || pomodoroFocus)
    }

    func setTimerChip(text: String?) {
        if let text {
            timerChip.text = text
            if timerChip.alpha == 0 {
                timerChip.run(.fadeAlpha(to: 0.9, duration: 0.3))
            }
        } else if timerChip.alpha > 0 {
            timerChip.run(.fadeAlpha(to: 0, duration: 0.3))
        }
    }

    /// Character's interactive bounds in scene coordinates.
    var characterHitRect: CGRect {
        character.hitBounds.offsetBy(dx: character.node.position.x,
                                     dy: character.node.position.y)
    }

    // MARK: - Inputs

    func apply(playback: PlaybackState) {
        lastPlayback = playback
        switch playback {
        case .closed, .stopped:
            setState(.sleeping)
        case .paused:
            setState(napping ? .sleeping : .idle)
        case .playing:
            setState(.vibing(energy: energy))
        }
    }

    func beat(strength: Float) {
        guard case .vibing = state else { return }
        character.onBeat(strength: strength)
    }

    func setEnergy(_ value: Float) {
        energy = value
        if case .vibing = state {
            setState(.vibing(energy: value))
        }
    }

    func trackChanged() {
        let now = Date.timeIntervalSinceReferenceDate
        recentTrackChanges = recentTrackChanges.filter { now - $0 < 10 }
        recentTrackChanges.append(now)
        if recentTrackChanges.count >= 3 {
            recentTrackChanges.removeAll()
            character.onSkipSpam()
        } else {
            character.onTrackChange()
        }
    }

    func pet(_ gesture: PetGesture) {
        character.onPet(gesture)
    }

    // MARK: - Companion inputs (priority: petting > dragging > reminders >
    // pomodoro > vibing > hunt > kneading > agent-thinking > idle > sleep)

    var isSleepingState: Bool {
        if case .sleeping = state { return true }
        return false
    }

    func cursorMoved(toRootPoint point: CGPoint?) {
        guard !isSleepingState else { return }
        character.setCursorPosition(point)
    }

    func typingRateChanged(_ rate: Double) {
        // Kneading needs quiet: never while music plays or asleep.
        guard case .idle = state else {
            character.setKneading(active: false, intensity: 0)
            return
        }
        let active = rate >= 1.5
        let intensity = Float(min(1, max(0, (rate - 1.5) / 6.5)))
        character.setKneading(active: active, intensity: intensity)
    }

    func typingBurst() {
        guard !isSleepingState else { return }
        character.onTypingBurst()
    }

    func cursorHunt() {
        // Music stays the star — hunting only interrupts idle.
        guard case .idle = state else { return }
        character.onCursorHunt()
    }

    func dragVelocityChanged(_ velocity: CGVector) {
        character.setDragVelocity(velocity)
    }

    func droppedAfterDrag() {
        character.onDropped()
    }

    func setAccentColor(_ color: NSColor) {
        character.setAccentColor(color)
    }

    // MARK: - State

    private var sleepPauseTimer: Timer?

    private func setState(_ newState: CharacterState, animated: Bool = true) {
        let fpsBefore = character.preferredFPS
        let wasSleeping = { if case .sleeping = self.state { return true }; return false }()
        state = newState
        character.setState(newState, animated: animated)
        if character.preferredFPS != fpsBefore {
            pushPreferredFPS()
        }

        // Hard constraint: the scene pauses entirely while sleeping. Give the
        // fall-asleep transition time to play, then stop rendering outright.
        let isSleeping = { if case .sleeping = newState { return true }; return false }()
        if isSleeping, !wasSleeping {
            sleepPauseTimer?.invalidate()
            sleepPauseTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
                guard let self, case .sleeping = self.state else { return }
                self.renderControl?.setRenderingPaused(true)
            }
        } else if !isSleeping {
            sleepPauseTimer?.invalidate()
            sleepPauseTimer = nil
            if wasSleeping {
                renderControl?.setRenderingPaused(false)
            }
        }
    }

    private func pushPreferredFPS() {
        renderControl?.setPreferredFPS(character.preferredFPS)
    }

    // MARK: - SKSceneDelegate

    func update(_ currentTime: TimeInterval, for scene: SKScene) {
        let delta: TimeInterval
        if let last = lastUpdateTime {
            delta = min(max(currentTime - last, 0), 0.1)
        } else {
            delta = 1.0 / 60.0
        }
        lastUpdateTime = currentTime
        character.update(deltaTime: delta, currentTime: currentTime)
    }
}
