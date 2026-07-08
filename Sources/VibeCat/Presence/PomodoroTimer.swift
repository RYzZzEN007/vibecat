import Foundation

/// Simple focus/break loop. The engine shows a pixel timer chip beside the
/// character; phase changes drive focused/celebrating behaviour.
final class PomodoroTimer {
    enum Phase {
        case work, rest
    }

    var onTick: ((String, Phase) -> Void)?
    var onPhaseChange: ((Phase) -> Void)?

    private(set) var running = false
    private var phase: Phase = .work
    private var deadline = Date()
    private var workDuration: TimeInterval = 25 * 60
    private var restDuration: TimeInterval = 5 * 60
    private var timer: Timer?

    func start(workMinutes: Int, breakMinutes: Int) {
        stop()
        workDuration = TimeInterval(workMinutes * 60)
        restDuration = TimeInterval(breakMinutes * 60)
        running = true
        phase = .work
        deadline = Date().addingTimeInterval(workDuration)
        onPhaseChange?(.work)
        let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.2
        self.timer = timer
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        running = false
    }

    private func tick() {
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 {
            phase = phase == .work ? .rest : .work
            deadline = Date().addingTimeInterval(phase == .work ? workDuration : restDuration)
            onPhaseChange?(phase)
        }
        let clamped = max(0, Int(deadline.timeIntervalSinceNow.rounded()))
        onTick?(String(format: "%02d:%02d", clamped / 60, clamped % 60), phase)
    }
}
