import AppKit

/// Care features on a slow heartbeat: stretch reminders, name greetings,
/// user message reminders, and the idle-away nap. Owns no UI — everything
/// is delivered through closures wired by the app delegate.
final class CompanionCoordinator {
    var showBubble: ((String, TimeInterval) -> Void)?
    var stretchNow: (() -> Void)?
    var celebrate: (() -> Void)?
    var setNapping: ((Bool) -> Void)?
    /// Most recent user-input timestamp (fed by InputMonitor).
    var lastActivityAt: () -> TimeInterval = { Date.timeIntervalSinceReferenceDate }
    var isMusicPlaying: () -> Bool = { false }

    private let preferences: Preferences
    private var timer: Timer?
    private var activeMinutes: TimeInterval = 0
    private var napping = false
    private var greetedToday = false

    private static let idleNapThreshold: TimeInterval = 5 * 60
    private static let tick: TimeInterval = 30

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [weak self] _ in
            self?.heartbeat()
        }
        timer.tolerance = 5
        self.timer = timer

        // Launch greeting, once the window has settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self else { return }
            self.showBubble?("hey, \(self.preferences.userName)!", 4)
            self.markGreetedToday()
        }
    }

    /// The user clicked the character while a bubble was up → snooze the
    /// stretch clock by 10 minutes.
    func snoozeReminders() {
        activeMinutes = max(0, activeMinutes - 10)
    }

    private func heartbeat() {
        let now = Date.timeIntervalSinceReferenceDate
        let idleFor = now - lastActivityAt()
        let active = idleFor < Self.idleNapThreshold

        updateNap(idleFor: idleFor)
        updateGreeting(active: active)
        updateStretch(active: active)
        deliverDueReminders()
    }

    // MARK: - Idle-away nap

    private func updateNap(idleFor: TimeInterval) {
        let shouldNap = idleFor >= Self.idleNapThreshold && !isMusicPlaying()
        guard shouldNap != napping else { return }
        napping = shouldNap
        setNapping?(shouldNap)
    }

    // MARK: - First-activity-of-day greeting

    private func updateGreeting(active: Bool) {
        let day = Calendar.current.startOfDay(for: Date())
        if preferences.lastGreetingDay != day {
            greetedToday = false
        }
        if !greetedToday, active {
            showBubble?("morning, \(preferences.userName)!", 4)
            markGreetedToday()
        }
    }

    private func markGreetedToday() {
        greetedToday = true
        preferences.lastGreetingDay = Calendar.current.startOfDay(for: Date())
    }

    // MARK: - Stretch reminders

    private func updateStretch(active: Bool) {
        guard preferences.stretchRemindersEnabled else { return }
        if active {
            activeMinutes += Self.tick / 60
        } else {
            activeMinutes = 0
        }
        if activeMinutes >= Double(preferences.stretchIntervalMinutes) {
            activeMinutes = 0
            stretchNow?()
            showBubble?("stretch, \(preferences.userName)!", 6)
        }
    }

    // MARK: - Message reminders

    private func deliverDueReminders() {
        let now = Date()
        var pending = preferences.reminders
        let due = pending.filter { $0.date <= now }
        guard !due.isEmpty else { return }
        pending.removeAll { $0.date <= now }
        preferences.reminders = pending
        for reminder in due {
            celebrate?()
            showBubble?(reminder.text, 8)
        }
    }
}
