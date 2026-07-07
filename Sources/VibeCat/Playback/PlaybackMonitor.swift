import AppKit

/// Observes Spotify playback without polling.
///
/// Sources, in order of preference:
/// 1. The distributed notification `com.spotify.client.PlaybackStateChanged`
///    (state + track metadata in userInfo).
/// 2. NSWorkspace launch/terminate notifications (detects Spotify open/close).
/// 3. One-shot AppleScript queries via `SpotifyClient` for anything the
///    notification doesn't carry (artwork URL, initial state at launch).
final class PlaybackMonitor {
    private static let spotifyNotification = Notification.Name("com.spotify.client.PlaybackStateChanged")

    private let spotify = SpotifyClient()

    private(set) var state: PlaybackState = .closed
    private(set) var track: TrackInfo?

    /// Fired on every state or track change, on the main thread.
    var onChange: ((PlaybackState, TrackInfo?) -> Void)?
    /// Fired when the track (by ID) changes while playing/paused.
    var onTrackChange: ((TrackInfo) -> Void)?

    func start() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(playbackStateChanged(_:)),
            name: Self.spotifyNotification,
            object: nil
        )

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(appLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification, object: nil
        )
        workspace.addObserver(
            self, selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil
        )

        refreshFromSpotify(reason: "startup")
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    // MARK: - Notification handlers

    @objc private func playbackStateChanged(_ note: Notification) {
        guard let info = note.userInfo else { return }

        let newState: PlaybackState
        switch info["Player State"] as? String {
        case "Playing": newState = .playing
        case "Paused": newState = .paused
        default: newState = spotify.isRunning ? .stopped : .closed
        }

        var newTrack: TrackInfo?
        if newState == .playing || newState == .paused, let title = info["Name"] as? String {
            let durationMs = (info["Duration"] as? NSNumber)?.doubleValue
            newTrack = TrackInfo(
                title: title,
                artist: info["Artist"] as? String ?? "",
                album: info["Album"] as? String ?? "",
                trackID: info["Track ID"] as? String,
                duration: durationMs.map { $0 / 1000.0 },
                artworkURL: nil
            )
        }

        apply(state: newState, track: newTrack)
    }

    @objc private func appLaunched(_ note: Notification) {
        guard bundleID(of: note) == SpotifyClient.bundleID else { return }
        Log.info("Spotify launched")
        // Spotify needs a moment before it responds to AppleEvents.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.refreshFromSpotify(reason: "Spotify launch")
        }
    }

    @objc private func appTerminated(_ note: Notification) {
        guard bundleID(of: note) == SpotifyClient.bundleID else { return }
        apply(state: .closed, track: nil)
    }

    private func bundleID(of note: Notification) -> String? {
        (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
    }

    // MARK: - State handling

    /// Re-queries Spotify's actual state. Used after display wake, where
    /// notifications may have been missed.
    func refresh() {
        refreshFromSpotify(reason: "manual refresh")
    }

    /// Queries Spotify directly (AppleScript). Used at startup and when
    /// Spotify launches, where no notification is available.
    private func refreshFromSpotify(reason: String) {
        guard spotify.isRunning else {
            apply(state: .closed, track: nil)
            return
        }
        Log.info("Querying Spotify via AppleScript (\(reason))…")
        guard let now = spotify.fetchNowPlaying() else {
            Log.error("Spotify query failed (permission not granted yet, or Spotify busy)")
            return
        }
        apply(state: now.state, track: now.track)
    }

    private func apply(state newState: PlaybackState, track newTrack: TrackInfo?) {
        let stateChanged = newState != state
        let trackChanged = newTrack != nil && newTrack?.trackID != track?.trackID

        guard stateChanged || trackChanged else { return }

        state = newState
        if let newTrack {
            track = newTrack
        } else if newState == .closed || newState == .stopped {
            track = nil
        }

        if trackChanged, var changed = track {
            // The notification doesn't carry artwork; fetch it via AppleScript.
            if changed.artworkURL == nil, let url = spotify.fetchArtworkURL() {
                changed.artworkURL = url
                track = changed
            }
            Log.info("Track: \"\(changed.title)\" — \(changed.artist) [\(changed.album)] artwork=\(changed.artworkURL?.absoluteString ?? "n/a")")
            onTrackChange?(changed)
        }

        if stateChanged {
            Log.info("Playback state → \(state)")
        }
        onChange?(state, track)
    }
}
