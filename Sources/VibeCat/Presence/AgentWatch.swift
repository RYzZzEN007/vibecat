import Foundation
import Darwin

/// Experimental: notices running `claude` CLI processes so the cat can
/// "think along" with an agent and celebrate when it finishes.
///
/// Detection is a cheap in-process scan (proc_listallpids + proc_name at
/// 0.5 Hz) — no subprocess spawning, no process arguments read, only the
/// short process name is compared.
final class AgentWatch {
    var onActiveChange: ((Bool) -> Void)?
    private(set) var active = false
    private var activeSince: TimeInterval = 0
    private var timer: Timer?

    /// Minimum run time before the end counts as "finished work" — filters
    /// out quick CLI invocations like `claude --help`.
    private static let minimumSession: TimeInterval = 15

    /// True when the just-ended session ran long enough to celebrate.
    private(set) var lastSessionWasSubstantial = false

    func start() {
        guard timer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = 0.5
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        active = false
    }

    private func poll() {
        let found = Self.claudeProcessRunning()
        guard found != active else { return }
        let now = Date.timeIntervalSinceReferenceDate
        if found {
            activeSince = now
        } else {
            lastSessionWasSubstantial = (now - activeSince) >= Self.minimumSession
        }
        active = found
        onActiveChange?(found)
    }

    private static func claudeProcessRunning() -> Bool {
        let capacity = 4096
        var pids = [pid_t](repeating: 0, count: capacity)
        let byteCount = proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.size))
        guard byteCount > 0 else { return false }
        let count = Int(byteCount)
        var nameBuffer = [CChar](repeating: 0, count: 64)
        for i in 0..<min(count, capacity) where pids[i] > 0 {
            nameBuffer[0] = 0
            proc_name(pids[i], &nameBuffer, 64)
            if strcmp(nameBuffer, "claude") == 0 {
                return true
            }
        }
        return false
    }
}
