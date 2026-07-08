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

    private let inputReactionsItem = NSMenuItem(title: "React to Typing & Cursor",
                                                action: #selector(toggleInputReactions), keyEquivalent: "")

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
        appearanceItem.submenu = appearanceMenu
        menu.addItem(appearanceItem)
        inputReactionsItem.target = self
        menu.addItem(inputReactionsItem)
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
    }

    @objc private func toggleInputReactions() {
        preferences.inputReactionsEnabled.toggle()
        onToggleInputReactions?(preferences.inputReactionsEnabled)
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
