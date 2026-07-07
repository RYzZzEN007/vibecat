import Foundation

/// Facade over the ScreenCaptureKit tap and the beat detector.
/// Activated only while music is playing; suspends capture otherwise.
final class AudioAnalyzer {
    /// Beat with strength 0…1. Main thread.
    var onBeat: ((Float) -> Void)?
    /// Smoothed energy 0…1. Main thread.
    var onEnergy: ((Float) -> Void)?

    private let processingQueue = DispatchQueue(label: "com.ryzzzen.vibecat.audio")
    private let tap: SpotifyAudioTap
    private let detector = BeatDetector()
    private var active = false
    private var retriesLeft = 0

    init() {
        tap = SpotifyAudioTap(sampleQueue: processingQueue)
        tap.onSamples = { [detector] samples, sampleRate in
            // Already on processingQueue; the detector is confined to it.
            detector.process(samples: samples, sampleRate: sampleRate)
        }
        tap.onFailure = { [weak self] message in
            self?.handleFailure(message)
        }
        detector.onBeat = { [weak self] strength in
            self?.onBeat?(strength)
        }
        detector.onEnergy = { [weak self] energy in
            self?.onEnergy?(energy)
        }
    }

    /// Main thread. Start/stop capture with playback.
    func setActive(_ shouldRun: Bool) {
        guard shouldRun != active else { return }
        active = shouldRun
        if shouldRun {
            retriesLeft = 3
            tap.start()
        } else {
            tap.stop()
            processingQueue.async { [detector] in
                detector.reset()
            }
        }
    }

    private func handleFailure(_ message: String) {
        Log.error("Audio capture unavailable: \(message)")
        guard active else { return }
        guard retriesLeft > 0 else {
            Log.error("Beat sync disabled for now — the character still reacts to play/pause, just without beat-accurate motion.")
            return
        }
        retriesLeft -= 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.active else { return }
            self.tap.start()
        }
    }
}
