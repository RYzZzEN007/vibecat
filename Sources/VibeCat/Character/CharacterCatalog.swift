import Foundation

/// Registry of available characters for the menu-bar picker.
enum CharacterCatalog {
    struct Entry {
        let id: String
        let displayName: String
        let make: () -> Character
    }

    static let defaultID = "pixel-black-cat"

    static let all: [Entry] = [
        Entry(id: "pixel-black-cat", displayName: "Pixel Black Cat", make: { PixelBlackCat() }),
        Entry(id: "earphone-cat", displayName: "Earphone Cat", make: { EarphoneCat() })
    ]

    static func make(id: String) -> Character {
        (all.first { $0.id == id } ?? all[0]).make()
    }
}
