import Foundation

/// High-level playback state the character engine will consume.
/// Deliberately independent of Spotify-specific vocabulary.
enum PlaybackState: Equatable {
    /// Spotify is not running at all.
    case closed
    /// Spotify is running but nothing is loaded/stopped.
    case stopped
    case paused
    case playing
}

/// Metadata for the currently loaded track.
struct TrackInfo: Equatable {
    let title: String
    let artist: String
    let album: String
    let trackID: String?
    /// Duration in seconds.
    let duration: Double?
    /// Album artwork URL (fetched via AppleScript; the distributed
    /// notification does not carry it).
    var artworkURL: URL?
}
