import SpriteKit

/// Fur variants map to the three sheets in the pack. Filenames contain a
/// Cyrillic 'х', so sheets are located by prefix rather than exact name.
enum FurVariant: String, CaseIterable {
    case black
    case ginger
    case white

    var displayName: String {
        switch self {
        case .black: return "Black"
        case .ginger: return "Ginger"
        case .white: return "White"
        }
    }

    /// Sheet filename prefix inside the pack directory.
    var filePrefix: String {
        switch self {
        case .black: return "cat 1"
        case .ginger: return "cat 2"
        case .white: return "cat 3"
        }
    }
}

/// Animations used by the app. Row/frame data verified against the pack's
/// labeled reference sheet — see docs/animation-map.json for the full map.
enum CatAnimation {
    case walkRight, walkLeft
    case runRight, runLeft
    case lieDownSleep
    case lickSitFront
    case meowSit, meowStand
    case scratchSitLeft, scratchSitRight
    case tailWagSitFront, tailWagSitLeft, tailWagSitRight
    case pawSwipeRightSitFront, pawSwipeLeftSitFront
    case yawnSit
    case sleepCurledLeft, sleepFlatLeft
    case eatStandFront
    case hissLeft, hissRight
    case jumpBack, jumpLeft, jumpRight
    case onHindLegs

    var rowAndCount: (row: Int, frames: Int) {
        switch self {
        case .walkRight: return (4, 6)
        case .walkLeft: return (5, 6)
        case .runRight: return (10, 5)
        case .runLeft: return (11, 5)
        case .lieDownSleep: return (6, 14)
        case .lickSitFront: return (12, 8)
        case .meowSit: return (14, 3)
        case .meowStand: return (16, 3)
        case .scratchSitLeft: return (17, 8)
        case .scratchSitRight: return (18, 8)
        case .tailWagSitFront: return (19, 5)
        case .tailWagSitLeft: return (21, 5)
        case .tailWagSitRight: return (22, 5)
        case .pawSwipeRightSitFront: return (36, 11)
        case .pawSwipeLeftSitFront: return (37, 11)
        case .yawnSit: return (43, 7)
        case .sleepCurledLeft: return (50, 2)
        case .sleepFlatLeft: return (52, 2)
        case .eatStandFront: return (56, 10)
        case .hissLeft: return (60, 2)
        case .hissRight: return (61, 2)
        case .jumpBack: return (62, 3)
        case .jumpLeft: return (63, 5)
        case .jumpRight: return (64, 5)
        case .onHindLegs: return (65, 4)
        }
    }
}

/// Loads a cat sheet and pre-slices every used animation into textures once.
/// All textures use nearest-neighbor filtering; no per-frame cropping at
/// render time.
final class SpriteSheetLibrary {
    static let frameSize: CGFloat = 64
    private static let sheetColumns: CGFloat = 14
    private static let sheetRows: CGFloat = 72

    private let sheet: SKTexture
    private var cache: [Int: [SKTexture]] = [:]   // keyed by row

    init?(sheetURL: URL) {
        guard let image = NSImage(contentsOf: sheetURL),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            Log.error("Sprite sheet failed to load: \(sheetURL.path)")
            return nil
        }
        sheet = SKTexture(cgImage: cgImage)
        sheet.filteringMode = .nearest

        // Pre-slice every animation the app uses.
        let all: [CatAnimation] = [
            .walkRight, .walkLeft, .runRight, .runLeft, .lieDownSleep,
            .lickSitFront, .meowSit, .meowStand, .scratchSitLeft, .scratchSitRight,
            .tailWagSitFront, .tailWagSitLeft, .tailWagSitRight,
            .pawSwipeRightSitFront, .pawSwipeLeftSitFront, .yawnSit,
            .sleepCurledLeft, .sleepFlatLeft, .eatStandFront,
            .hissLeft, .hissRight, .jumpBack, .jumpLeft, .jumpRight, .onHindLegs
        ]
        for animation in all {
            let (row, count) = animation.rowAndCount
            cache[row] = (0..<count).map { column in
                let rect = CGRect(
                    x: CGFloat(column) / Self.sheetColumns,
                    y: 1 - CGFloat(row + 1) / Self.sheetRows,
                    width: 1 / Self.sheetColumns,
                    height: 1 / Self.sheetRows
                )
                let texture = SKTexture(rect: rect, in: sheet)
                texture.filteringMode = .nearest
                return texture
            }
        }
    }

    func frames(_ animation: CatAnimation) -> [SKTexture] {
        cache[animation.rowAndCount.row] ?? []
    }

    // MARK: - Sheet discovery

    /// Looks for the pack in the app bundle, then the working directory
    /// (dev runs), then an explicit override. Returns nil when the pack
    /// isn't installed — callers fall back to the code-drawn characters.
    static func locateSheet(for variant: FurVariant) -> URL? {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("catpack"))
        }
        candidates.append(URL(fileURLWithPath: "assets/catpack/PACK"))
        if let override = ProcessInfo.processInfo.environment["VIBECAT_ASSETS"] {
            candidates.append(URL(fileURLWithPath: override))
        }

        let fm = FileManager.default
        for directory in candidates {
            guard let entries = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
                continue
            }
            if let match = entries.first(where: {
                $0.pathExtension.lowercased() == "png" &&
                $0.lastPathComponent.hasPrefix(variant.filePrefix)
            }) {
                return match
            }
        }
        return nil
    }
}
