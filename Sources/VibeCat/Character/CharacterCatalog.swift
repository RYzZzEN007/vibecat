import Foundation

/// Registry of available characters for the menu-bar picker.
enum CharacterCatalog {
    struct Entry {
        let id: String
        let displayName: String
        let make: (Preferences) -> Character
    }

    static let defaultID = "sprite-cat"

    static let all: [Entry] = [
        Entry(id: "sprite-cat", displayName: "Sprite Cat", make: { prefs in
            let variant = FurVariant(rawValue: prefs.furVariantID) ?? .black
            if let sprite = SpriteBlackCat.makeIfAvailable(variant: variant) {
                return sprite
            }
            Log.error("Sprite pack not found (assets/catpack) — falling back to Pixel Black Cat")
            return PixelBlackCat()
        }),
        Entry(id: "pixel-black-cat", displayName: "Pixel Black Cat", make: { prefs in
            let cat = PixelBlackCat()
            if prefs.eyeColorID != "Amber" {
                cat.applyPalette(.palette(forEyeColor: prefs.eyeColorID))
            }
            return cat
        }),
        Entry(id: "earphone-cat", displayName: "Earphone Cat", make: { _ in EarphoneCat() })
    ]

    static func make(id: String, preferences: Preferences) -> Character {
        (all.first { $0.id == id } ?? all[0]).make(preferences)
    }
}
