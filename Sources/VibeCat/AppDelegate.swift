import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private var engine: CharacterEngine?
    private let playback = PlaybackMonitor()
    private let audio = AudioAnalyzer()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let engine = CharacterEngine(character: EarphoneCat(),
                                     sceneSize: OverlayWindowController.windowSize)
        let overlay = OverlayWindowController(scene: engine.scene)
        engine.renderControl = overlay
        overlay.show()
        self.engine = engine
        self.overlay = overlay

        audio.onBeat = { [weak engine] strength in
            engine?.beat(strength: strength)
        }
        audio.onEnergy = { [weak engine] energy in
            engine?.setEnergy(energy)
        }

        playback.onChange = { [weak engine, weak self] state, _ in
            engine?.apply(playback: state)
            self?.audio.setActive(state == .playing)
        }
        playback.onTrackChange = { [weak engine] _ in
            engine?.trackChanged()
        }
        playback.start()
        engine.apply(playback: playback.state)
        audio.setActive(playback.state == .playing)

        Log.info("VibeCat running — quit with: pkill -x VibeCat")
    }
}
