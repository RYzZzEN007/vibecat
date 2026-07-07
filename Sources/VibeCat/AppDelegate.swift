import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private var engine: CharacterEngine?
    private let playback = PlaybackMonitor()
    private let audio = AudioAnalyzer()
    private let themer = ArtworkThemer()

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
        playback.onTrackChange = { [weak engine, weak self] track in
            engine?.trackChanged()
            self?.themer.accentColor(for: track) { color in
                engine?.setAccentColor(color)
            }
        }

        overlay.petHandler = { [weak engine] gesture in
            engine?.pet(gesture)
        }
        overlay.dragEndedHandler = { [weak engine] in
            engine?.droppedAfterDrag()
        }
        overlay.enableInteraction(hitRect: engine.characterHitRect)

        playback.start()
        engine.apply(playback: playback.state)
        audio.setActive(playback.state == .playing)

        Log.info("VibeCat running — quit with: pkill -x VibeCat")
    }
}
