import AppKit

/// UserDefaults-backed settings: character window position (per display),
/// visibility, and window level.
final class Preferences {
    private let defaults = UserDefaults.standard

    private enum Key {
        static let positions = "windowPositions"
        static let visible = "characterVisible"
        static let alwaysOnTop = "alwaysOnTop"
        static let selectedCharacter = "selectedCharacter"
        static let furVariant = "furVariant"
    }

    var selectedCharacterID: String {
        get { defaults.string(forKey: Key.selectedCharacter) ?? CharacterCatalog.defaultID }
        set { defaults.set(newValue, forKey: Key.selectedCharacter) }
    }

    var furVariantID: String {
        get { defaults.string(forKey: Key.furVariant) ?? FurVariant.black.rawValue }
        set { defaults.set(newValue, forKey: Key.furVariant) }
    }

    var inputReactionsEnabled: Bool {
        get { defaults.object(forKey: "inputReactionsEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "inputReactionsEnabled") }
    }

    var userName: String {
        get { defaults.string(forKey: "userName") ?? "Dhruv" }
        set { defaults.set(newValue, forKey: "userName") }
    }

    var peekModeEnabled: Bool {
        get { defaults.object(forKey: "peekModeEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "peekModeEnabled") }
    }

    var stretchRemindersEnabled: Bool {
        get { defaults.object(forKey: "stretchRemindersEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "stretchRemindersEnabled") }
    }

    var stretchIntervalMinutes: Int {
        get { max(5, defaults.object(forKey: "stretchIntervalMinutes") as? Int ?? 45) }
        set { defaults.set(newValue, forKey: "stretchIntervalMinutes") }
    }

    var agentWatchEnabled: Bool {
        get { defaults.object(forKey: "agentWatchEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "agentWatchEnabled") }
    }

    var lastGreetingDay: Date? {
        get { defaults.object(forKey: "lastGreetingDay") as? Date }
        set { defaults.set(newValue, forKey: "lastGreetingDay") }
    }

    struct Reminder: Codable {
        let text: String
        let date: Date
    }

    var reminders: [Reminder] {
        get {
            guard let data = defaults.data(forKey: "reminders"),
                  let decoded = try? JSONDecoder().decode([Reminder].self, from: data) else { return [] }
            return decoded
        }
        set {
            defaults.set((try? JSONEncoder().encode(newValue)) ?? Data(), forKey: "reminders")
        }
    }

    var pomodoroWorkMinutes: Int {
        get { max(1, defaults.object(forKey: "pomodoroWorkMinutes") as? Int ?? 25) }
        set { defaults.set(newValue, forKey: "pomodoroWorkMinutes") }
    }

    var pomodoroBreakMinutes: Int {
        get { max(1, defaults.object(forKey: "pomodoroBreakMinutes") as? Int ?? 5) }
        set { defaults.set(newValue, forKey: "pomodoroBreakMinutes") }
    }

    var eyeColorID: String {
        get { defaults.string(forKey: "eyeColor") ?? "Amber" }
        set { defaults.set(newValue, forKey: "eyeColor") }
    }

    var characterVisible: Bool {
        get { defaults.object(forKey: Key.visible) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.visible) }
    }

    var alwaysOnTop: Bool {
        get { defaults.object(forKey: Key.alwaysOnTop) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.alwaysOnTop) }
    }

    // MARK: - Window position (keyed per display)

    func savePosition(_ origin: CGPoint, for screen: NSScreen) {
        var positions = defaults.dictionary(forKey: Key.positions) as? [String: String] ?? [:]
        positions[key(for: screen)] = NSStringFromPoint(origin)
        defaults.set(positions, forKey: Key.positions)
    }

    func position(for screen: NSScreen) -> CGPoint? {
        guard let positions = defaults.dictionary(forKey: Key.positions) as? [String: String],
              let stored = positions[key(for: screen)] else { return nil }
        return NSPointFromString(stored)
    }

    func clearPositions() {
        defaults.removeObject(forKey: Key.positions)
    }

    private func key(for screen: NSScreen) -> String {
        "\(screen.localizedName)-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
    }
}
