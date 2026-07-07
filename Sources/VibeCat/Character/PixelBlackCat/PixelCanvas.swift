import SpriteKit

/// A tiny CPU-side pixel grid for authoring pixel-art textures in code.
/// Draw with pixel primitives, then bake into an `SKTexture` with
/// nearest-neighbor filtering so scaled sprites stay crisp and chunky.
final class PixelCanvas {
    let width: Int
    let height: Int
    private var pixels: [UInt8]   // RGBA8, row-major, top row first

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    // MARK: - Primitives (y = 0 is the top row, like image coordinates)

    func set(_ x: Int, _ y: Int, _ color: NSColor) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        guard let rgb = color.usingColorSpace(.sRGB) else { return }
        let i = (y * width + x) * 4
        pixels[i] = UInt8(rgb.redComponent * 255)
        pixels[i + 1] = UInt8(rgb.greenComponent * 255)
        pixels[i + 2] = UInt8(rgb.blueComponent * 255)
        pixels[i + 3] = UInt8(rgb.alphaComponent * 255)
    }

    func clear(_ x: Int, _ y: Int) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        let i = (y * width + x) * 4
        pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0; pixels[i + 3] = 0
    }

    func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: NSColor) {
        for py in y..<(y + h) {
            for px in x..<(x + w) {
                set(px, py, color)
            }
        }
    }

    /// Pixel-center-inside test — produces the classic quantized ellipse.
    func fillEllipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, _ color: NSColor) {
        guard rx > 0, ry > 0 else { return }
        for py in 0..<height {
            for px in 0..<width {
                let nx = (CGFloat(px) + 0.5 - cx) / rx
                let ny = (CGFloat(py) + 0.5 - cy) / ry
                if nx * nx + ny * ny <= 1 {
                    set(px, py, color)
                }
            }
        }
    }

    // MARK: - Baking

    func texture() -> SKTexture {
        let data = Data(pixels)
        let provider = CGDataProvider(data: data as CFData)!
        let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .nearest
        return texture
    }

    /// Bakes into a sprite scaled up by `scale` (logical pixel → points).
    func sprite(scale: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture())
        node.setScale(scale)
        return node
    }
}
