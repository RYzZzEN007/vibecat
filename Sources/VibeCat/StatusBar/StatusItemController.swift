import AppKit
import ServiceManagement

/// Menu bar presence: now-playing line, visibility / always-on-top toggles,
/// position reset, launch at login, quit.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let nowPlayingItem = NSMenuItem(title: "Nothing playing", action: nil, keyEquivalent: "")
    private let visibilityItem: NSMenuItem
    private let alwaysOnTopItem: NSMenuItem
    private let launchAtLoginItem: NSMenuItem

    private let preferences: Preferences

    var onToggleVisibility: ((Bool) -> Void)?
    var onToggleAlwaysOnTop: ((Bool) -> Void)?
    var onResetPosition: (() -> Void)?
    var onSelectCharacter: ((String) -> Void)?
    var onSelectFur: ((FurVariant) -> Void)?
    var onToggleInputReactions: ((Bool) -> Void)?
    var onTogglePeek: ((Bool) -> Void)?
    var onToggleStretch: ((Bool) -> Void)?
    var onToggleAgentWatch: ((Bool) -> Void)?
    var onTogglePomodoro: (() -> Void)?
    var onPomodoroSettings: (() -> Void)?
    var onSetName: (() -> Void)?
    var onSetReminder: (() -> Void)?
    var onSelectEyeColor: ((String) -> Void)?
    /// Set by the app delegate so the menu title reflects the session.
    var pomodoroRunning = false

    private let inputReactionsItem = NSMenuItem(title: "React to Typing & Cursor",
                                                action: #selector(toggleInputReactions), keyEquivalent: "")
    private let peekItem = NSMenuItem(title: "Peek During Fullscreen",
                                      action: #selector(togglePeek), keyEquivalent: "")
    private let stretchItem = NSMenuItem(title: "Stretch Reminders",
                                         action: #selector(toggleStretch), keyEquivalent: "")
    private let agentWatchItem = NSMenuItem(title: "Watch Claude Agents (Experimental)",
                                            action: #selector(toggleAgentWatch), keyEquivalent: "")
    private let pomodoroItem = NSMenuItem(title: "Start Pomodoro",
                                          action: #selector(togglePomodoro), keyEquivalent: "")
    private let eyeColorMenu = NSMenu()
    static let eyeColors = ["Amber", "Green", "Blue"]

    private let characterMenu = NSMenu()
    private let appearanceMenu = NSMenu()

    init(preferences: Preferences) {
        self.preferences = preferences
        visibilityItem = NSMenuItem(title: "Hide Character", action: #selector(toggleVisibility), keyEquivalent: "")
        alwaysOnTopItem = NSMenuItem(title: "Always on Top", action: #selector(toggleAlwaysOnTop), keyEquivalent: "")
        launchAtLoginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        super.init()

        statusItem.button?.image = Self.makeCatGlyph()

        let menu = NSMenu()
        menu.delegate = self
        nowPlayingItem.isEnabled = false
        menu.addItem(nowPlayingItem)
        menu.addItem(.separator())
        for item in [visibilityItem, alwaysOnTopItem] {
            item.target = self
            menu.addItem(item)
        }
        let resetItem = NSMenuItem(title: "Reset Position", action: #selector(resetPosition), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let characterItem = NSMenuItem(title: "Character", action: nil, keyEquivalent: "")
        for entry in CharacterCatalog.all {
            let item = NSMenuItem(title: entry.displayName, action: #selector(selectCharacter(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry.id
            characterMenu.addItem(item)
        }
        characterItem.submenu = characterMenu
        menu.addItem(characterItem)

        let appearanceItem = NSMenuItem(title: "Appearance", action: nil, keyEquivalent: "")
        for variant in FurVariant.allCases {
            let item = NSMenuItem(title: "\(variant.displayName) Fur", action: #selector(selectFur(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = variant.rawValue
            appearanceMenu.addItem(item)
        }
        appearanceMenu.addItem(.separator())
        let eyeItem = NSMenuItem(title: "Eye Color (Pixel Cat)", action: nil, keyEquivalent: "")
        for color in Self.eyeColors {
            let item = NSMenuItem(title: color, action: #selector(selectEyeColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = color
            eyeColorMenu.addItem(item)
        }
        eyeItem.submenu = eyeColorMenu
        appearanceMenu.addItem(eyeItem)
        appearanceItem.submenu = appearanceMenu
        menu.addItem(appearanceItem)
        menu.addItem(.separator())

        // Companion features.
        for item in [inputReactionsItem, peekItem, stretchItem, agentWatchItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        pomodoroItem.target = self
        menu.addItem(pomodoroItem)
        let pomodoroSettings = NSMenuItem(title: "Pomodoro Settings…", action: #selector(pomodoroSettingsTapped), keyEquivalent: "")
        pomodoroSettings.target = self
        menu.addItem(pomodoroSettings)
        let reminderItem = NSMenuItem(title: "Set Reminder…", action: #selector(setReminderTapped), keyEquivalent: "")
        reminderItem.target = self
        menu.addItem(reminderItem)
        let nameItem = NSMenuItem(title: "Set Name…", action: #selector(setNameTapped), keyEquivalent: "")
        nameItem.target = self
        menu.addItem(nameItem)
        menu.addItem(.separator())
        launchAtLoginItem.target = self
        menu.addItem(launchAtLoginItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit VibeCat", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu
    }

    func update(nowPlaying: String?) {
        nowPlayingItem.title = nowPlaying ?? "Nothing playing"
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        visibilityItem.title = preferences.characterVisible ? "Hide Character" : "Show Character"
        alwaysOnTopItem.state = preferences.alwaysOnTop ? .on : .off
        launchAtLoginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for item in characterMenu.items {
            item.state = (item.representedObject as? String) == preferences.selectedCharacterID ? .on : .off
        }
        for item in appearanceMenu.items {
            item.state = (item.representedObject as? String) == preferences.furVariantID ? .on : .off
        }
        inputReactionsItem.state = preferences.inputReactionsEnabled ? .on : .off
        peekItem.state = preferences.peekModeEnabled ? .on : .off
        stretchItem.state = preferences.stretchRemindersEnabled ? .on : .off
        agentWatchItem.state = preferences.agentWatchEnabled ? .on : .off
        pomodoroItem.title = pomodoroRunning ? "Stop Pomodoro" : "Start Pomodoro (\(preferences.pomodoroWorkMinutes)/\(preferences.pomodoroBreakMinutes))"
        for item in eyeColorMenu.items {
            item.state = (item.representedObject as? String) == preferences.eyeColorID ? .on : .off
        }
    }

    @objc private func toggleInputReactions() {
        preferences.inputReactionsEnabled.toggle()
        onToggleInputReactions?(preferences.inputReactionsEnabled)
    }

    @objc private func togglePeek() {
        preferences.peekModeEnabled.toggle()
        onTogglePeek?(preferences.peekModeEnabled)
    }

    @objc private func toggleStretch() {
        preferences.stretchRemindersEnabled.toggle()
        onToggleStretch?(preferences.stretchRemindersEnabled)
    }

    @objc private func toggleAgentWatch() {
        preferences.agentWatchEnabled.toggle()
        onToggleAgentWatch?(preferences.agentWatchEnabled)
    }

    @objc private func togglePomodoro() {
        onTogglePomodoro?()
    }

    @objc private func pomodoroSettingsTapped() {
        onPomodoroSettings?()
    }

    @objc private func setNameTapped() {
        onSetName?()
    }

    @objc private func setReminderTapped() {
        onSetReminder?()
    }

    @objc private func selectEyeColor(_ sender: NSMenuItem) {
        guard let color = sender.representedObject as? String else { return }
        preferences.eyeColorID = color
        onSelectEyeColor?(color)
    }

    @objc private func selectCharacter(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              id != preferences.selectedCharacterID else { return }
        preferences.selectedCharacterID = id
        onSelectCharacter?(id)
    }

    @objc private func selectFur(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let variant = FurVariant(rawValue: raw),
              raw != preferences.furVariantID else { return }
        preferences.furVariantID = raw
        onSelectFur?(variant)
    }

    // MARK: - Actions

    @objc private func toggleVisibility() {
        preferences.characterVisible.toggle()
        onToggleVisibility?(preferences.characterVisible)
    }

    @objc private func toggleAlwaysOnTop() {
        preferences.alwaysOnTop.toggle()
        onToggleAlwaysOnTop?(preferences.alwaysOnTop)
    }

    @objc private func resetPosition() {
        onResetPosition?()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            Log.error("Launch-at-login toggle failed: \(error.localizedDescription)")
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Glyph

    /// 18×18 template image of a cat head, drawn in code like everything else.
    private static func makeCatGlyph() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()

            let ears = NSBezierPath()
            ears.move(to: NSPoint(x: 2.5, y: 9))
            ears.line(to: NSPoint(x: 3.5, y: 16.5))
            ears.line(to: NSPoint(x: 8, y: 12.5))
            ears.close()
            ears.move(to: NSPoint(x: 15.5, y: 9))
            ears.line(to: NSPoint(x: 14.5, y: 16.5))
            ears.line(to: NSPoint(x: 10, y: 12.5))
            ears.close()
            ears.fill()

            NSBezierPath(ovalIn: NSRect(x: 2, y: 1, width: 14, height: 13)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
