import SpriteKit

/// Playback-driven behavioural states a character can be in.
enum CharacterState: Equatable {
    case sleeping
    case idle
    case vibing(energy: Float)
}

enum PetGesture {
    case hover
    case click
}

/// A desktop companion character. The engine drives characters purely
/// through this protocol — nothing outside the concrete implementation may
/// assume what the character looks like.
protocol Character: AnyObject {
    /// Root node the scene displays.
    var node: SKNode { get }
    /// Interactive bounds in the root node's coordinate space. Used for
    /// petting hit-tests and click-through management.
    var hitBounds: CGRect { get }
    /// Frame rate the current state needs; the engine throttles the view.
    var preferredFPS: Int { get }

    /// `animated: false` applies the pose immediately (initial setup and
    /// offscreen preview rendering).
    func setState(_ state: CharacterState, animated: Bool)
    func onBeat(strength: Float)
    func onTrackChange()
    func onPet(_ gesture: PetGesture)
    /// Three or more track changes within a few seconds.
    func onSkipSpam()
    /// The user dragged the character somewhere and let go.
    func onDropped()
    func setAccentColor(_ color: NSColor)
    /// Driven once per rendered frame.
    func update(deltaTime: TimeInterval, currentTime: TimeInterval)

    // MARK: Companion-mode hooks (optional — default no-ops)

    /// Cursor position in the character's root coordinate space, or nil
    /// when unknown. Characters may glance at / turn toward it.
    func setCursorPosition(_ position: CGPoint?)
    /// Sustained typing with no music → kneading. `intensity` 0…1 follows
    /// the typing rate.
    func setKneading(active: Bool, intensity: Float)
    /// Rapid burst typing → brief comic overheat.
    func onTypingBurst()
    /// Fast cursor play near the character → pounce-ready crouch.
    func onCursorHunt()
    /// Live drag telemetry for mochi stretch/wobble; `velocity` in pt/s in
    /// root space. Called with .zero when the drag ends.
    func setDragVelocity(_ velocity: CGVector)
    /// A reminder/celebration moment: hop + optional speech bubble text is
    /// handled by the engine; characters add their flourish.
    func onCelebrate()
    /// Stretch-reminder moment: an exaggerated stretch.
    func onStretch()
    /// Agent-thinking ambience (subtle, layered under everything).
    func setThinkingAlong(_ active: Bool)
}

extension Character {
    func setCursorPosition(_ position: CGPoint?) {}
    func setKneading(active: Bool, intensity: Float) {}
    func onTypingBurst() {}
    func onCursorHunt() {}
    func setDragVelocity(_ velocity: CGVector) {}
    func onCelebrate() {}
    func onStretch() {}
    func setThinkingAlong(_ active: Bool) {}
}
