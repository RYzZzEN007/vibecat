import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private var engine: CharacterEngine?
    private var statusBar: StatusItemController?
    private let playback = PlaybackMonitor()
    private let audio = AudioAnalyzer()
    private let themer = ArtworkThemer()
    private let preferences = Preferences()
    private let inputMonitor = InputMonitor()
    private var systemObservers: [Any] = []
    private var currentAccent: NSColor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let engine = CharacterEngine(character: CharacterCatalog.make(id: preferences.selectedCharacterID,
                                                                      preferences: preferences),
                                     sceneSize: OverlayWindowController.windowSize)
        let overlay = OverlayWindowController(scene: engine.scene)
        engine.renderControl = overlay
        overlay.preferences = preferences
        self.engine = engine
        self.overlay = overlay

        let statusBar = StatusItemController(preferences: preferences)
        self.statusBar = statusBar

        wireAudio()
        wirePlayback()
        wireInteraction(overlay: overlay)
        wireMenu(statusBar: statusBar, overlay: overlay)
        overlay.enableInteraction(hitRect: engine.characterHitRect)

        overlay.setAlwaysOnTop(preferences.alwaysOnTop)
        overlay.show()
        overlay.startOcclusionTracking()
        if !preferences.characterVisible {
            overlay.setVisible(false)
        }
        observeSystemChanges(overlay: overlay)

        wireInputReactions(overlay: overlay)

        playback.start()
        engine.apply(playback: playback.state)
        audio.setActive(playback.state == .playing)
        statusBar.update(nowPlaying: nowPlayingText(state: playback.state, track: playback.track))
        if let track = playback.track {
            themer.accentColor(for: track) { [weak self] color in
                self?.currentAccent = color
                self?.engine?.setAccentColor(color)
            }
        }

        Log.info("VibeCat running — use the menu bar cat to quit")
    }

    // MARK: - Character switching

    /// Rebuilds the engine + scene for the given character. All event wiring
    /// references `self?.engine`, so nothing else needs to be re-hooked.
    private func activateCharacter(id: String) {
        guard let overlay else { return }
        let engine = CharacterEngine(character: CharacterCatalog.make(id: id, preferences: preferences),
                                     sceneSize: OverlayWindowController.windowSize)
        engine.renderControl = overlay
        self.engine = engine
        overlay.present(scene: engine.scene)
        overlay.updateHitRect(engine.characterHitRect)
        engine.apply(playback: playback.state)
        if let accent = currentAccent {
            engine.setAccentColor(accent)
        }
        Log.info("Character switched to \(id)")
    }

    // MARK: - Wiring

    private func wireAudio() {
        audio.onBeat = { [weak self] strength in
            self?.engine?.beat(strength: strength)
        }
        audio.onEnergy = { [weak self] energy in
            self?.engine?.setEnergy(energy)
        }
    }

    /// Mouse/typing reactions. The global key monitor needs the user to
    /// grant Accessibility; everything degrades gracefully without it.
    private func wireInputReactions(overlay: OverlayWindowController) {
        inputMonitor.huntRegionProvider = { [weak overlay] in
            overlay?.characterScreenRect
        }
        inputMonitor.onMouseSample = { [weak self, weak overlay] screenPoint in
            guard let self, let overlay, let engine = self.engine else { return }
            // Screen → character-root coordinates.
            let origin = overlay.window.frame.origin
            let sceneSize = OverlayWindowController.windowSize
            let rootPoint = CGPoint(
                x: screenPoint.x - origin.x - sceneSize.width / 2,
                y: screenPoint.y - origin.y - (sceneSize.height / 2 - 6)
            )
            engine.cursorMoved(toRootPoint: rootPoint)
        }
        inputMonitor.onTypingRate = { [weak self] rate in
            self?.engine?.typingRateChanged(rate)
        }
        inputMonitor.onTypingBurst = { [weak self] in
            self?.engine?.typingBurst()
        }
        inputMonitor.onCursorHunt = { [weak self] in
            self?.engine?.cursorHunt()
        }
        overlay.dragVelocityHandler = { [weak self] velocity in
            self?.engine?.dragVelocityChanged(velocity)
        }
        if preferences.inputReactionsEnabled {
            inputMonitor.start(promptForPermission: true)
        }
    }

    private func syncInputMonitorSuspension(playbackState: PlaybackState) {
        guard preferences.inputReactionsEnabled else { return }
        // All input polling stops while the character sleeps.
        if playbackState == .closed || playbackState == .stopped {
            inputMonitor.suspend()
        } else {
            inputMonitor.resume()
        }
    }

    private func wirePlayback() {
        playback.onChange = { [weak self] state, track in
            self?.engine?.apply(playback: state)
            self?.audio.setActive(state == .playing)
            self?.statusBar?.update(nowPlaying: self?.nowPlayingText(state: state, track: track))
            self?.syncInputMonitorSuspension(playbackState: state)
        }
        playback.onTrackChange = { [weak self] track in
            self?.engine?.trackChanged()
            self?.themer.accentColor(for: track) { color in
                self?.currentAccent = color
                self?.engine?.setAccentColor(color)
            }
        }
    }

    private func wireInteraction(overlay: OverlayWindowController) {
        overlay.petHandler = { [weak self] gesture in
            self?.engine?.pet(gesture)
        }
        overlay.dragEndedHandler = { [weak self] in
            self?.engine?.droppedAfterDrag()
        }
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
        statusBar.onSelectCharacter = { [weak self] id in
            self?.activateCharacter(id: id)
        }
        statusBar.onToggleInputReactions = { [weak self] enabled in
            guard let self else { return }
            if enabled {
                self.inputMonitor.start(promptForPermission: true)
                self.syncInputMonitorSuspension(playbackState: self.playback.state)
            } else {
                self.inputMonitor.suspend()
                self.engine?.typingRateChanged(0)
                self.engine?.cursorMoved(toRootPoint: nil)
            }
        }
        statusBar.onSelectFur = { [weak self] variant in
            if let sprite = self?.engine?.character as? SpriteBlackCat {
                sprite.applyVariant(variant)
            } else if self?.preferences.selectedCharacterID == CharacterCatalog.defaultID {
                self?.activateCharacter(id: CharacterCatalog.defaultID)
            }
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
