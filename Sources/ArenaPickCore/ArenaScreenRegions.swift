import Foundation

public enum ArenaScreenRegions {
    public static func isOfferTitle(x: Double, y: Double) -> Bool {
        // The name ribbon is well above card rules text. A wider vertical
        // region lets body words such as “Préparation” win fuzzy OCR matches.
        offerSlot(x: x, y: y) != nil
    }

    /// Assign only the central card ribbons to their physical offer slots.
    public static func offerSlot(x: Double, y: Double) -> Int? {
        guard y >= 0.56 && y <= 0.68, x >= 0.12 && x <= 0.65 else { return nil }
        // Divide the central board into three adaptive horizontal bands.
        // Fixed card centers failed in narrower Hearthstone window sizes and
        // disproportionately dropped the leftmost 1/3 title.
        let slot = Int((x - 0.12) / ((0.65 - 0.12) / 3))
        return min(max(slot, 0), 2)
    }

    public static func isDeckTitle(x: Double, y: Double) -> Bool {
        x >= 0.70 && x <= 0.98 && y >= 0.18 && y <= 0.96
    }

    public static func isHeroClassLabel(x: Double, y: Double) -> Bool {
        x >= 0.12 && x <= 0.48 && y >= 0.08 && y <= 0.28
    }
}

public enum ArenaClassDetector {
    private static let labels: [String: Set<String>] = [
        "death-knight": ["deathknight", "chevalierdelamort"],
        "demon-hunter": ["demonhunter", "chasseurdedemons"],
        "druid": ["druid", "druide"],
        "hunter": ["hunter", "chasseur"],
        "mage": ["mage"],
        "paladin": ["paladin"],
        "priest": ["priest", "pretre"],
        "rogue": ["rogue", "voleur"],
        "shaman": ["shaman", "chaman"],
        "warlock": ["warlock", "demoniste"],
        "warrior": ["warrior", "guerrier"],
    ]

    public static func className(from label: String) -> String? {
        let key = CardNameMatcher.normalize(label)
        return labels.first(where: { $0.value.contains(key) })?.key
    }
}
