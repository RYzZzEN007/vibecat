import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayWindowController?
    private let playback = PlaybackMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let overlay = OverlayWindowController()
        overlay.show()
        self.overlay = overlay

        // Phase 1: the monitor logs every transition; the character engine
        // hooks in here in Phase 2.
        playback.start()

        Log.info("VibeCat running — placeholder shown bottom-right. Quit with: pkill -x VibeCat")
    }
}
