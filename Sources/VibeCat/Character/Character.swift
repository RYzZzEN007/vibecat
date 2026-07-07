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
}
