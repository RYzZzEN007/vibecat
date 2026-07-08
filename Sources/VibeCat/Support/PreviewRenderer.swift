import AppKit
import SpriteKit

/// Development helper: `VibeCat --render-preview <dir>` renders the character
/// in each state to PNG files and exits. Used to iterate on the character's
/// look without eyeballing a live window.
final class PreviewRenderDelegate: NSObject, NSApplicationDelegate {
    private let outputDirectory: URL

    init(outputPath: String) {
        outputDirectory = URL(fileURLWithPath: outputPath, isDirectory: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let states: [(name: String, state: CharacterState)] = [
            ("idle", .idle),
            ("sleeping", .sleeping),
            ("vibing", .vibing(energy: 0.85))
        ]

        let view = SKView(frame: CGRect(x: 0, y: 0, width: 460, height: 460))
        var failures = 0

        for entry in CharacterCatalog.all {
            for (name, state) in states {
                let scene = SKScene(size: CGSize(width: 460, height: 460))
                scene.backgroundColor = NSColor(white: 0.12, alpha: 1)   // dark backdrop to judge silhouette

                let container = SKNode()
                container.position = CGPoint(x: 230, y: 245)
                container.setScale(2)
                scene.addChild(container)

                let character = entry.make(Preferences())
                character.setState(state, animated: false)
                container.addChild(character.node)

                // Let the cable/tail simulation settle into a natural drape.
                // Kept under 2.5s so the snapshot can't land mid-blink.
                var time: TimeInterval = 0
                for _ in 0..<140 {
                    time += 1.0 / 60.0
                    character.update(deltaTime: 1.0 / 60.0, currentTime: time)
                }

                view.presentScene(scene)
                guard let texture = view.texture(from: scene) else {
                    Log.error("Preview render failed for \(entry.id) state \(name)")
                    failures += 1
                    continue
                }
                let cgImage = texture.cgImage()
                let rep = NSBitmapImageRep(cgImage: cgImage)
                guard let png = rep.representation(using: .png, properties: [:]) else {
                    failures += 1
                    continue
                }
                let url = outputDirectory.appendingPathComponent("\(entry.id)-\(name).png")
                do {
                    try png.write(to: url)
                    Log.info("Preview written: \(url.path)")
                } catch {
                    Log.error("Preview write failed: \(error)")
                    failures += 1
                }
            }
        }
        exit(failures == 0 ? 0 : 1)
    }
}
