import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private var engine: CharacterEngine?
    private var statusBar: StatusItemController?
    private let playback = PlaybackMonitor()
    private let audio = AudioAnalyzer()
    private let themer = ArtworkThemer()
    private let preferences = Preferences()
    private var systemObservers: [Any] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let engine = CharacterEngine(character: EarphoneCat(),
                                     sceneSize: OverlayWindowController.windowSize)
        let overlay = OverlayWindowController(scene: engine.scene)
        engine.renderControl = overlay
        overlay.preferences = preferences
        self.engine = engine
        self.overlay = overlay

        let statusBar = StatusItemController(preferences: preferences)
        self.statusBar = statusBar

        wireAudio(engine: engine)
        wirePlayback(engine: engine, statusBar: statusBar)
        wireInteraction(engine: engine, overlay: overlay)
        wireMenu(statusBar: statusBar, overlay: overlay)

        overlay.setAlwaysOnTop(preferences.alwaysOnTop)
        overlay.show()
        overlay.startOcclusionTracking()
        if !preferences.characterVisible {
            overlay.setVisible(false)
        }
        observeSystemChanges(overlay: overlay)

        playback.start()
        engine.apply(playback: playback.state)
        audio.setActive(playback.state == .playing)
        statusBar.update(nowPlaying: nowPlayingText(state: playback.state, track: playback.track))

        Log.info("VibeCat running — use the menu bar cat to quit")
    }

    // MARK: - Wiring

    private func wireAudio(engine: CharacterEngine) {
        audio.onBeat = { [weak engine] strength in
            engine?.beat(strength: strength)
        }
        audio.onEnergy = { [weak engine] energy in
            engine?.setEnergy(energy)
        }
    }

    private func wirePlayback(engine: CharacterEngine, statusBar: StatusItemController) {
        playback.onChange = { [weak engine, weak self] state, track in
            engine?.apply(playback: state)
            self?.audio.setActive(state == .playing)
            self?.statusBar?.update(nowPlaying: self?.nowPlayingText(state: state, track: track))
        }
        playback.onTrackChange = { [weak engine, weak self] track in
            engine?.trackChanged()
            self?.themer.accentColor(for: track) { color in
                engine?.setAccentColor(color)
            }
        }
    }

    private func wireInteraction(engine: CharacterEngine, overlay: OverlayWindowController) {
        overlay.petHandler = { [weak engine] gesture in
            engine?.pet(gesture)
        }
        overlay.dragEndedHandler = { [weak engine] in
            engine?.droppedAfterDrag()
        }
        overlay.enableInteraction(hitRect: engine.characterHitRect)
    }

    private func wireMenu(statusBar: StatusItemController, overlay: OverlayWindowController) {
        statusBar.onToggleVisibility = { [weak overlay] visible in
            overlay?.setVisible(visible)
        }
        statusBar.onToggleAlwaysOnTop = { [weak overlay] onTop in
            overlay?.setAlwaysOnTop(onTop)
        }
        statusBar.onResetPosition = { [weak overlay, weak self] in
            self?.preferences.clearPositions()
            overlay?.positionBottomRight()
        }
    }

    /// Display wake and screen-layout changes can invalidate both the
    /// window position and any playback state we missed while asleep.
    private func observeSystemChanges(overlay: OverlayWindowController) {
        let wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self, weak overlay] _ in
            self?.playback.refresh()
            overlay?.clampToScreen()
        }
        let screens = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak overlay] _ in
            overlay?.clampToScreen()
        }
        systemObservers = [wake, screens]
    }

    private func nowPlayingText(state: PlaybackState, track: TrackInfo?) -> String? {
        guard let track, state == .playing || state == .paused else { return nil }
        let prefix = state == .paused ? "⏸ " : "♪ "
        return prefix + "\(track.title) — \(track.artist)"
    }
}
