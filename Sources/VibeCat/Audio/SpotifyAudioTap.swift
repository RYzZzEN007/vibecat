import AppKit
import ScreenCaptureKit
import CoreMedia

/// Captures the Spotify app's audio (and only Spotify's) via ScreenCaptureKit
/// per-app audio capture. Emits raw mono Float samples on the provided queue.
///
/// Requires the Screen Recording permission (audio capture lives under it).
final class SpotifyAudioTap: NSObject, SCStreamDelegate, SCStreamOutput {
    /// Mono samples + their sample rate, delivered on `sampleQueue`.
    var onSamples: (([Float], Double) -> Void)?
    /// Capture became unavailable (permission, Spotify gone, stream error).
    /// Delivered on the main thread.
    var onFailure: ((String) -> Void)?
    /// Capture actually started. Main thread.
    var onStarted: (() -> Void)?

    private let sampleQueue: DispatchQueue
    private var stream: SCStream?
    private var wantsCapture = false
    private(set) var isCapturing = false

    init(sampleQueue: DispatchQueue) {
        self.sampleQueue = sampleQueue
        super.init()
    }

    // MARK: - Control (main thread)

    func start() {
        wantsCapture = true
        guard !isCapturing, stream == nil else { return }

        guard CGPreflightScreenCaptureAccess() else {
            // Shows the system dialog the first time; afterwards the user
            // must flip the toggle in System Settings manually.
            CGRequestScreenCaptureAccess()
            onFailure?("Screen Recording permission not granted. Enable VibeCat under System Settings → Privacy & Security → Screen & System Audio Recording, then relaunch.")
            return
        }

        SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: false) { [weak self] content, error in
            DispatchQueue.main.async {
                self?.startStream(content: content, error: error)
            }
        }
    }

    func stop() {
        wantsCapture = false
        guard let stream else { return }
        self.stream = nil
        isCapturing = false
        stream.stopCapture { error in
            if let error {
                Log.info("Audio tap stop: \(error.localizedDescription)")
            }
        }
    }

    private func startStream(content: SCShareableContent?, error: Error?) {
        guard wantsCapture, stream == nil else { return }
        if let error {
            onFailure?("Shareable content query failed: \(error.localizedDescription)")
            return
        }
        guard let content,
              let spotify = content.applications.first(where: { $0.bundleIdentifier == SpotifyClient.bundleID }) else {
            onFailure?("Spotify not found among capturable applications")
            return
        }
        guard let display = content.displays.first else {
            onFailure?("No display available for the capture filter")
            return
        }

        let filter = SCContentFilter(display: display, including: [spotify], exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = true
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        // Video is unavoidable in the SCK stream; make it as cheap as possible
        // and never attach a video output.
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.showsCursor = false

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        do {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: sampleQueue)
        } catch {
            onFailure?("Could not attach audio output: \(error.localizedDescription)")
            return
        }

        self.stream = stream
        stream.startCapture { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.stream = nil
                    self.isCapturing = false
                    self.onFailure?("Capture failed to start: \(error.localizedDescription)")
                } else {
                    self.isCapturing = true
                    Log.info("Spotify audio capture running")
                    self.onStarted?()
                }
            }
        }
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.stream = nil
            self.isCapturing = false
            if self.wantsCapture {
                self.onFailure?("Capture stopped: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio,
              sampleBuffer.isValid,
              let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee,
              CMSampleBufferGetNumSamples(sampleBuffer) > 0 else { return }

        let channelCount = max(1, Int(asbd.mChannelsPerFrame))
        let bufferCount = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0 ? channelCount : 1
        let listSize = MemoryLayout<AudioBufferList>.size + (bufferCount - 1) * MemoryLayout<AudioBuffer>.size
        let listPointer = UnsafeMutableRawPointer.allocate(byteCount: listSize,
                                                           alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { listPointer.deallocate() }
        var blockBuffer: CMBlockBuffer?

        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: listPointer.assumingMemoryBound(to: AudioBufferList.self),
            bufferListSize: listSize,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return }

        let buffers = UnsafeMutableAudioBufferListPointer(listPointer.assumingMemoryBound(to: AudioBufferList.self))
        guard buffers.count > 0, let firstData = buffers[0].mData else { return }

        var mono: [Float]
        if (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0 {
            let frames = Int(buffers[0].mDataByteSize) / MemoryLayout<Float>.size
            let left = firstData.assumingMemoryBound(to: Float.self)
            mono = [Float](repeating: 0, count: frames)
            if buffers.count > 1, let rightData = buffers[1].mData {
                let right = rightData.assumingMemoryBound(to: Float.self)
                for i in 0..<frames {
                    mono[i] = (left[i] + right[i]) * 0.5
                }
            } else {
                mono.withUnsafeMutableBufferPointer { dst in
                    dst.baseAddress!.update(from: left, count: frames)
                }
            }
        } else {
            let totalValues = Int(buffers[0].mDataByteSize) / MemoryLayout<Float>.size
            let frames = totalValues / channelCount
            let interleaved = firstData.assumingMemoryBound(to: Float.self)
            mono = [Float](repeating: 0, count: frames)
            for frame in 0..<frames {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += interleaved[frame * channelCount + channel]
                }
                mono[frame] = sum / Float(channelCount)
            }
        }

        onSamples?(mono, asbd.mSampleRate)
    }
}
