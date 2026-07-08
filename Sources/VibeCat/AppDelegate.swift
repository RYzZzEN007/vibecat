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
    private lazy var companion = CompanionCoordinator(preferences: preferences)
    private let fullscreen = FullscreenDetector()
    private let pomodoro = PomodoroTimer()
    private let agentWatch = AgentWatch()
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
        wireCompanion(overlay: overlay, statusBar: statusBar)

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

    // MARK: - Companion mode (B2–B4)

    private func wireCompanion(overlay: OverlayWindowController, statusBar: StatusItemController) {
        // Care coordinator: greetings, stretch, reminders, idle-away nap.
        companion.showBubble = { [weak self] text, duration in
            self?.engine?.showBubble(text, duration: duration)
        }
        companion.stretchNow = { [weak self] in
            self?.engine?.stretchReminder()
        }
        companion.celebrate = { [weak self] in
            self?.engine?.celebrate()
        }
        companion.setNapping = { [weak self] napping in
            self?.engine?.setNapping(napping)
        }
        companion.lastActivityAt = { [weak self] in
            self?.inputMonitor.lastActivityAt ?? Date.timeIntervalSinceReferenceDate
        }
        companion.isMusicPlaying = { [weak self] in
            self?.playback.state == .playing
        }
        companion.start()

        // Peek mode during fullscreen contexts. Music outranks peeking.
        fullscreen.onChange = { [weak self, weak overlay] isFullscreen in
            guard let self else { return }
            let shouldPeek = isFullscreen && self.preferences.peekModeEnabled && self.playback.state != .playing
            overlay?.setPeeking(shouldPeek)
        }
        if preferences.peekModeEnabled {
            fullscreen.start()
        }
        statusBar.onTogglePeek = { [weak self, weak overlay] enabled in
            if enabled {
                self?.fullscreen.start()
            } else {
                self?.fullscreen.stop()
                overlay?.setPeeking(false)
            }
        }

        // Pomodoro.
        pomodoro.onTick = { [weak self] text, _ in
            self?.engine?.setTimerChip(text: text)
        }
        pomodoro.onPhaseChange = { [weak self] phase in
            guard let self, let engine = self.engine else { return }
            switch phase {
            case .work:
                engine.setPomodoroFocus(true)
                engine.showBubble("focus time!", duration: 4)
            case .rest:
                engine.setPomodoroFocus(false)
                engine.celebrate()
                engine.showBubble("break time, \(self.preferences.userName)!", duration: 5)
            }
        }
        statusBar.onTogglePomodoro = { [weak self, weak statusBar] in
            guard let self else { return }
            if self.pomodoro.running {
                self.pomodoro.stop()
                self.engine?.setTimerChip(text: nil)
                self.engine?.setPomodoroFocus(false)
                statusBar?.pomodoroRunning = false
            } else {
                self.pomodoro.start(workMinutes: self.preferences.pomodoroWorkMinutes,
                                    breakMinutes: self.preferences.pomodoroBreakMinutes)
                statusBar?.pomodoroRunning = true
            }
        }
        statusBar.onPomodoroSettings = { [weak self] in
            self?.promptForPomodoroSettings()
        }

        // Agent watch (experimental).
        agentWatch.onActiveChange = { [weak self] active in
            guard let self, self.preferences.agentWatchEnabled else { return }
            self.engine?.setAgentThinking(active)
            if !active, self.agentWatch.lastSessionWasSubstantial {
                self.engine?.celebrate()
                self.engine?.showBubble("done!", duration: 4)
            }
        }
        if preferences.agentWatchEnabled {
            agentWatch.start()
        }
        statusBar.onToggleAgentWatch = { [weak self] enabled in
            if enabled {
                self?.agentWatch.start()
            } else {
                self?.agentWatch.stop()
                self?.engine?.setAgentThinking(false)
            }
        }

        statusBar.onToggleStretch = { _ in }   // persisted flag is read directly
        statusBar.onSetName = { [weak self] in
            self?.promptForName()
        }
        statusBar.onSetReminder = { [weak self] in
            self?.promptForReminder()
        }
        statusBar.onSelectEyeColor = { [weak self] color in
            if let pixelCat = self?.engine?.character as? PixelBlackCat {
                pixelCat.applyPalette(.palette(forEyeColor: color))
            }
        }
    }

    // MARK: - Dialogs

    private func promptForName() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "What should the cat call you?"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = preferences.userName
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = field.stringValue.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty {
                preferences.userName = name
            }
        }
    }

    private func promptForReminder() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Set a reminder"
        alert.informativeText = "The cat will deliver it with a hop."
        let container = NSStackView(frame: NSRect(x: 0, y: 0, width: 240, height: 58))
        container.orientation = .vertical
        container.alignment = .leading
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "drink water"
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = [.hourMinute, .yearMonthDay]
        picker.dateValue = Date().addingTimeInterval(3600)
        container.addArrangedSubview(field)
        container.addArrangedSubview(picker)
        alert.accessoryView = container
        alert.addButton(withTitle: "Set")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let text = field.stringValue.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return }
            var pending = preferences.reminders
            pending.append(Preferences.Reminder(text: text, date: picker.dateValue))
            preferences.reminders = pending
        }
    }

    private func promptForPomodoroSettings() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Pomodoro lengths (minutes)"
        let container = NSStackView(frame: NSRect(x: 0, y: 0, width: 200, height: 28))
        container.orientation = .horizontal
        let work = NSTextField(frame: NSRect(x: 0, y: 0, width: 60, height: 24))
        work.stringValue = String(preferences.pomodoroWorkMinutes)
        let rest = NSTextField(frame: NSRect(x: 0, y: 0, width: 60, height: 24))
        rest.stringValue = String(preferences.pomodoroBreakMinutes)
        container.addArrangedSubview(NSTextField(labelWithString: "Work"))
        container.addArrangedSubview(work)
        container.addArrangedSubview(NSTextField(labelWithString: "Break"))
        container.addArrangedSubview(rest)
        alert.accessoryView = container
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            if let workMinutes = Int(work.stringValue), workMinutes > 0 {
                preferences.pomodoroWorkMinutes = workMinutes
            }
            if let breakMinutes = Int(rest.stringValue), breakMinutes > 0 {
                preferences.pomodoroBreakMinutes = breakMinutes
            }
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
            guard let self else { return }
            // Clicking while a bubble is up dismisses it and snoozes the
            // stretch clock instead of petting.
            if gesture == .click, self.engine?.isBubbleVisible == true {
                self.engine?.dismissBubble()
                self.companion.snoozeReminders()
                return
            }
            self.engine?.pet(gesture)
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
