import AppKit

/// Read-only AppleScript bridge to the Spotify desktop app.
///
/// Only ever queries state — never controls playback and never launches
/// Spotify (all calls are guarded by `isRunning` so an idle `tell` can't
/// accidentally boot the app).
final class SpotifyClient {
    static let bundleID = "com.spotify.client"

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    struct NowPlaying {
        let state: PlaybackState
        let track: TrackInfo?
    }

    /// Unit separator — safe to split on since it can't appear in track metadata.
    private static let separator = Swift.Character(UnicodeScalar(31))

    /// Snapshot of Spotify's current player state and track via AppleScript.
    /// Triggers the macOS Automation permission prompt on first use.
    func fetchNowPlaying() -> NowPlaying? {
        guard isRunning else { return NowPlaying(state: .closed, track: nil) }

        // Note: avoid short identifiers like `st` — AppleScript's lexer
        // reserves ordinal suffixes (1st, 2nd, …) and fails to compile.
        let source = """
        set sep to character id 31
        tell application "Spotify"
            set stateText to (player state as text)
            if stateText is "stopped" then return stateText
            set theTrack to current track
            return stateText & sep & (name of theTrack) & sep & (artist of theTrack) \
        & sep & (album of theTrack) & sep & (id of theTrack) \
        & sep & ((duration of theTrack) as text) & sep & (artwork url of theTrack)
        end tell
        """

        guard let raw = runAppleScript(source) else { return nil }
        let parts = raw.split(separator: Self.separator, omittingEmptySubsequences: false).map(String.init)

        let state: PlaybackState
        switch parts.first {
        case "playing": state = .playing
        case "paused": state = .paused
        default: state = .stopped
        }

        guard parts.count >= 7, state != .stopped else {
            return NowPlaying(state: state, track: nil)
        }

        let durationMs = Double(parts[5])
        let track = TrackInfo(
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            trackID: parts[4],
            duration: durationMs.map { $0 / 1000.0 },
            artworkURL: URL(string: parts[6])
        )
        return NowPlaying(state: state, track: track)
    }

    /// Fetches just the artwork URL for the current track.
    func fetchArtworkURL() -> URL? {
        guard isRunning else { return nil }
        let source = """
        tell application "Spotify"
            if player state is stopped then return ""
            return artwork url of current track
        end tell
        """
        guard let raw = runAppleScript(source), !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    private func runAppleScript(_ source: String) -> String? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "\(errorInfo)"
            Log.error("AppleScript failed: \(message)")
            return nil
        }
        return result.stringValue
    }
}
