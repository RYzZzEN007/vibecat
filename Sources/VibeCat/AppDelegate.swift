import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private var engine: CharacterEngine?
    private let playback = PlaybackMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let engine = CharacterEngine(character: EarphoneCat(),
                                     sceneSize: OverlayWindowController.windowSize)
        let overlay = OverlayWindowController(scene: engine.scene)
        engine.renderControl = overlay
        overlay.show()
        self.engine = engine
        self.overlay = overlay

        playback.onChange = { [weak engine] state, _ in
            engine?.apply(playback: state)
        }
        playback.onTrackChange = { [weak engine] _ in
            engine?.trackChanged()
        }
        playback.start()
        engine.apply(playback: playback.state)

        Log.info("VibeCat running — quit with: pkill -x VibeCat")
    }
}
