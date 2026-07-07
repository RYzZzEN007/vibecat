import Foundation
import Accelerate

/// Turns a raw audio sample stream into beat events and a 0…1 energy value.
///
/// Pipeline (per 512-sample hop over a 1024-sample Hann window):
///   FFT → magnitude spectrum → spectral flux + bass-band flux → onset
///   function → adaptive-threshold peak picking → beats.
///   RMS loudness + spectral centroid → smoothed energy.
///
/// All processing happens on the caller's (audio) queue; callbacks are
/// dispatched to the main thread. Tuned to feel right, not to win MIREX.
final class BeatDetector {
    /// Beat with strength 0…1. Main thread.
    var onBeat: ((Float) -> Void)?
    /// Smoothed energy 0…1, ~20 Hz. Main thread.
    var onEnergy: ((Float) -> Void)?

    private let fftSize = 1024
    private let hopSize = 512
    private let binCount = 512
    private let fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)
    private let window = vDSP.window(ofType: Float.self,
                                     usingSequence: .hanningDenormalized,
                                     count: 1024,
                                     isHalfWindow: false)

    // Persistent work buffers (no per-hop allocation).
    private var pending: [Float] = []
    private var frame = [Float](repeating: 0, count: 1024)
    private var windowed = [Float](repeating: 0, count: 1024)
    private var realIn = [Float](repeating: 0, count: 512)
    private var imagIn = [Float](repeating: 0, count: 512)
    private var realOut = [Float](repeating: 0, count: 512)
    private var imagOut = [Float](repeating: 0, count: 512)
    private var magnitudes = [Float](repeating: 0, count: 512)
    private var previousMagnitudes = [Float](repeating: 0, count: 512)
    private var fluxDiff = [Float](repeating: 0, count: 512)

    // Onset statistics.
    private var onsetHistory = [Float](repeating: 0, count: 128)
    private var onsetWriteIndex = 0
    private var onsetFilled = 0
    private var onsetPrevious: Float = 0
    private var onsetBeforePrevious: Float = 0

    // Timing.
    private var sampleRate: Double = 48_000
    private var hopClock: Double = 0
    private var lastBeatAt: Double = -10
    private var recentBeatIntervals: [Double] = []
    private var beatsSinceLog = 0

    // Energy.
    private var smoothedEnergy: Float = 0
    private var hopsSinceEnergyEmit = 0

    func reset() {
        pending.removeAll(keepingCapacity: true)
        previousMagnitudes = [Float](repeating: 0, count: binCount)
        onsetFilled = 0
        onsetWriteIndex = 0
        onsetPrevious = 0
        onsetBeforePrevious = 0
        hopClock = 0
        lastBeatAt = -10
        recentBeatIntervals.removeAll()
        smoothedEnergy = 0
        DispatchQueue.main.async { [weak self] in self?.onEnergy?(0) }
    }

    func process(samples: [Float], sampleRate: Double) {
        self.sampleRate = sampleRate
        pending.append(contentsOf: samples)
        while pending.count >= fftSize {
            frame.replaceSubrange(0..<fftSize, with: pending[0..<fftSize])
            analyzeFrame()
            pending.removeFirst(hopSize)
            hopClock += Double(hopSize) / sampleRate
        }
    }

    // MARK: - Analysis

    private func analyzeFrame() {
        guard let fft else { return }

        vDSP.multiply(frame, window, result: &windowed)

        windowed.withUnsafeBufferPointer { windowedPointer in
            windowedPointer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: binCount) { complexPointer in
                realIn.withUnsafeMutableBufferPointer { r in
                    imagIn.withUnsafeMutableBufferPointer { i in
                        var input = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                        vDSP_ctoz(complexPointer, 2, &input, 1, vDSP_Length(self.binCount))
                    }
                }
            }
        }
        realIn.withUnsafeBufferPointer { rIn in
            imagIn.withUnsafeBufferPointer { iIn in
                realOut.withUnsafeMutableBufferPointer { rOut in
                    imagOut.withUnsafeMutableBufferPointer { iOut in
                        let input = DSPSplitComplex(realp: UnsafeMutablePointer(mutating: rIn.baseAddress!),
                                                    imagp: UnsafeMutablePointer(mutating: iIn.baseAddress!))
                        var output = DSPSplitComplex(realp: rOut.baseAddress!, imagp: iOut.baseAddress!)
                        fft.forward(input: input, output: &output)
                        vDSP.squareMagnitudes(output, result: &self.magnitudes)
                    }
                }
            }
        }
        vForce.sqrt(magnitudes, result: &magnitudes)

        // Spectral flux (half-wave rectified frame-to-frame increase).
        vDSP.subtract(magnitudes, previousMagnitudes, result: &fluxDiff)
        vDSP.threshold(fluxDiff, to: 0, with: .zeroFill, result: &fluxDiff)
        let flux = vDSP.sum(fluxDiff)
        var bassFlux: Float = 0
        for bin in 1...6 {   // ≈47–280 Hz at 48 kHz / 1024
            bassFlux += fluxDiff[bin]
        }
        previousMagnitudes = magnitudes

        let onset = flux + 2.5 * bassFlux
        detectBeat(onset: onset)
        updateEnergy()
    }

    private func detectBeat(onset: Float) {
        onsetHistory[onsetWriteIndex] = onset
        onsetWriteIndex = (onsetWriteIndex + 1) % onsetHistory.count
        onsetFilled = min(onsetHistory.count, onsetFilled + 1)

        defer {
            onsetBeforePrevious = onsetPrevious
            onsetPrevious = onset
        }
        // Wait for ~0.5 s of statistics before trusting the threshold.
        guard onsetFilled >= 48 else { return }

        let history = onsetFilled == onsetHistory.count
            ? onsetHistory
            : Array(onsetHistory[0..<onsetFilled])
        let mean = vDSP.mean(history)
        let meanSquare = vDSP.meanSquare(history)
        let std = sqrt(max(0, meanSquare - mean * mean))

        let threshold = mean + 1.5 * std
        let candidate = onsetPrevious
        let isLocalPeak = candidate >= onsetBeforePrevious && candidate >= onset
        let sinceLast = hopClock - lastBeatAt

        guard candidate > threshold, isLocalPeak, sinceLast > 0.28 else { return }

        if lastBeatAt > 0 {
            recentBeatIntervals.append(sinceLast)
            if recentBeatIntervals.count > 12 {
                recentBeatIntervals.removeFirst()
            }
        }
        lastBeatAt = hopClock

        let strength = min(1, (candidate - mean) / (3.5 * std + .ulpOfOne))
        DispatchQueue.main.async { [weak self] in self?.onBeat?(strength) }

        beatsSinceLog += 1
        if beatsSinceLog >= 12, recentBeatIntervals.count >= 6 {
            beatsSinceLog = 0
            let sorted = recentBeatIntervals.sorted()
            let median = sorted[sorted.count / 2]
            let bpm = 60.0 / median
            let energy = smoothedEnergy
            DispatchQueue.main.async {
                Log.info(String(format: "Beat tracking ≈ %.0f BPM, energy %.2f", bpm, energy))
            }
        }
    }

    private lazy var binRamp: [Float] = (0..<binCount).map(Float.init)

    private func updateEnergy() {
        let rms = vDSP.rootMeanSquare(frame)
        let db = 20 * log10(max(rms, 1e-6))
        let loudness = max(0, min(1, (db + 55) / 40))

        // Spectral centroid → brightness. Bright tracks feel more energetic
        // at the same loudness.
        var brightness: Float = 0
        let magnitudeSum = vDSP.sum(magnitudes)
        if magnitudeSum > 1e-6 {
            let centroidBin = vDSP.dot(binRamp, magnitudes) / magnitudeSum
            let centroidHz = centroidBin * Float(sampleRate) / Float(fftSize)
            brightness = max(0, min(1, (centroidHz - 400) / 3600))
        }

        let target = max(0, min(1, 0.78 * loudness + 0.22 * brightness))
        // Fast attack, slow release — reacts to drops, ignores brief silences.
        let rate: Float = target > smoothedEnergy ? 0.35 : 0.04
        smoothedEnergy += (target - smoothedEnergy) * rate

        hopsSinceEnergyEmit += 1
        if hopsSinceEnergyEmit >= 4 {   // ≈ every 43 ms
            hopsSinceEnergyEmit = 0
            let value = smoothedEnergy
            DispatchQueue.main.async { [weak self] in self?.onEnergy?(value) }
        }
    }
}
