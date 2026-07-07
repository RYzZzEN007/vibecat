import AppKit

let app = NSApplication.shared
let arguments = CommandLine.arguments

if let flagIndex = arguments.firstIndex(of: "--render-preview"), flagIndex + 1 < arguments.count {
    let previewDelegate = PreviewRenderDelegate(outputPath: arguments[flagIndex + 1])
    app.delegate = previewDelegate
    app.setActivationPolicy(.accessory)
    app.run()
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
