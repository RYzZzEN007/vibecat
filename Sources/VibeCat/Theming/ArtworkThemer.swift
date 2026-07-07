import AppKit

/// Downloads album artwork, extracts a dominant accent color, and caches the
/// result per track. Colors are normalized into a pleasant accent range so a
/// murky cover still produces a usable tint.
final class ArtworkThemer {
    static let defaultAccent = NSColor(red: 0.91, green: 0.91, blue: 0.91, alpha: 1)

    private var cache: [String: NSColor] = [:]
    private var currentRequestKey: String?
    private let workQueue = DispatchQueue(label: "com.ryzzzen.vibecat.artwork", qos: .utility)

    /// Main thread. Completion fires on the main thread with the accent
    /// color (or the neutral default when artwork is missing/unusable).
    /// Stale responses (user already skipped on) are dropped.
    func accentColor(for track: TrackInfo, completion: @escaping (NSColor) -> Void) {
        let key = track.trackID ?? track.artworkURL?.absoluteString ?? "\(track.title)|\(track.artist)"
        currentRequestKey = key

        if let cached = cache[key] {
            completion(cached)
            return
        }
        guard let url = track.artworkURL else {
            completion(Self.defaultAccent)
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self else { return }
            self.workQueue.async {
                let color = data.flatMap(Self.dominantColor(fromImageData:)) ?? Self.defaultAccent
                DispatchQueue.main.async {
                    self.cache[key] = color
                    guard self.currentRequestKey == key else { return }
                    completion(color)
                }
            }
        }.resume()
    }

    // MARK: - Color extraction

    private static func dominantColor(fromImageData data: Data) -> NSColor? {
        guard let image = NSImage(data: data) else { return nil }
        let side = 24
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: side,
                                         pixelsHigh: side,
                                         bitsPerSample: 8,
                                         samplesPerPixel: 4,
                                         hasAlpha: true,
                                         isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0,
                                         bitsPerPixel: 0) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side),
                   from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()

        // Weighted hue histogram: saturated, mid-brightness pixels dominate.
        let bucketCount = 12
        var bucketWeight = [CGFloat](repeating: 0, count: bucketCount)
        var bucketHue = [CGFloat](repeating: 0, count: bucketCount)
        var bucketSat = [CGFloat](repeating: 0, count: bucketCount)
        var bucketBri = [CGFloat](repeating: 0, count: bucketCount)

        for y in 0..<side {
            for x in 0..<side {
                guard let pixel = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, alpha: CGFloat = 0
                pixel.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alpha)
                guard alpha > 0.5, sat > 0.15, bri > 0.15, bri < 0.97 else { continue }
                let weight = sat * bri
                let bucket = min(bucketCount - 1, Int(hue * CGFloat(bucketCount)))
                bucketWeight[bucket] += weight
                bucketHue[bucket] += hue * weight
                bucketSat[bucket] += sat * weight
                bucketBri[bucket] += bri * weight
            }
        }

        guard let best = bucketWeight.indices.max(by: { bucketWeight[$0] < bucketWeight[$1] }),
              bucketWeight[best] > 0.5 else {
            return nil   // grayscale/dark cover → caller falls back to default
        }

        let weight = bucketWeight[best]
        let hue = bucketHue[best] / weight
        // Normalize into accent territory: saturated enough to notice,
        // bright enough to glow on a dark desktop.
        let saturation = min(0.85, max(0.45, bucketSat[best] / weight))
        let brightness = min(0.95, max(0.60, bucketBri[best] / weight))
        return NSColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
    }
}
