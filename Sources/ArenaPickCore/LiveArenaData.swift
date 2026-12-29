import Foundation

public struct HearthstoneCard: Codable, Sendable {
    public let id: String
    public let name: String
    public let cost: Int
    public let cardClass: String?
    public let type: String?
    public let mechanics: [String]
    public let referencedTags: [String]
    public let race: String?

    private enum CodingKeys: String, CodingKey {
        case id, name, cost, cardClass, type, mechanics, referencedTags, race
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        cost = try values.decodeIfPresent(Int.self, forKey: .cost) ?? 0
        cardClass = try values.decodeIfPresent(String.self, forKey: .cardClass)
        type = try values.decodeIfPresent(String.self, forKey: .type)
        mechanics = try values.decodeIfPresent([String].self, forKey: .mechanics) ?? []
        referencedTags = try values.decodeIfPresent([String].self, forKey: .referencedTags) ?? []
        race = try values.decodeIfPresent(String.self, forKey: .race)
    }

    public init(id: String, name: String, cost: Int, cardClass: String? = nil, type: String? = nil,
                mechanics: [String] = [], referencedTags: [String] = [], race: String? = nil) {
        self.id = id
        self.name = name
        self.cost = cost
        self.cardClass = cardClass
        self.type = type
        self.mechanics = mechanics
        self.referencedTags = referencedTags
        self.race = race
    }
}

public enum HearthArenaTierList {
    /// Reads the public tier-list page's displayed scores, grouped by class.
    public static func parse(_ html: String) throws -> [String: [String: Double]] {
        let section = try NSRegularExpression(pattern: #"<section class="tab tierlist ([a-z-]+)[^"]*"[^>]*>"#)
        let card = try NSRegularExpression(pattern: #"<dl class="card score_[^"]+">[\s\S]*?data-card-image="[^"]*/([A-Za-z0-9_]+)\.[^"]+"[\s\S]*?<dd class="score [^"]+">\s*(-?\d+(?:\.\d+)?)\s*</dd>"#)
        let ns = html as NSString
        let sections = section.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var result: [String: [String: Double]] = [:]
        for (index, match) in sections.enumerated() {
            let name = ns.substring(with: match.range(at: 1))
            let start = NSMaxRange(match.range)
            let end = index + 1 < sections.count ? sections[index + 1].range.location : ns.length
            let body = ns.substring(with: NSRange(location: start, length: end - start))
            let bodyNS = body as NSString
            var scores: [String: Double] = [:]
            for entry in card.matches(in: body, range: NSRange(location: 0, length: bodyNS.length)) {
                if let score = Double(bodyNS.substring(with: entry.range(at: 2))) {
                    scores[bodyNS.substring(with: entry.range(at: 1))] = score
                }
            }
            if !scores.isEmpty { result[name] = scores }
        }
        guard !result.isEmpty else { throw RatingCatalogError.emptyRatings }
        return result
    }
}

public enum HearthArenaScoreLookup {
    /// HearthstoneJSON may resolve a localized title to a Core or legacy
    /// reprint ID, while public tier lists often store the original set ID.
    /// Prefer an exact tier ID and fall back only across known reprint prefixes.
    public static func score(cardID: String, cardClass: String,
                             tiers: [String: [String: Double]]) -> Double? {
        guard let classScores = tiers[cardClass] else { return nil }
        if let exact = classScores[cardID] { return exact }
        let aliases: [String]
        if cardID.lowercased().hasPrefix("core_") {
            aliases = [String(cardID.dropFirst("Core_".count))]
        } else if cardID.lowercased().hasPrefix("van_") {
            aliases = [String(cardID.dropFirst("VAN_".count))]
        } else {
            aliases = []
        }
        return aliases.lazy.compactMap { classScores[$0] }.first
    }
}

public struct DeckScoreAdjustment: Equatable, Sendable {
    public let curvePoints: Double
    public let synergyPoints: Double
    public let maturity: Double

    public var total: Double { curvePoints + synergyPoints }

    public init(curvePoints: Double, synergyPoints: Double, maturity: Double) {
        self.curvePoints = curvePoints
        self.synergyPoints = synergyPoints
        self.maturity = maturity
    }
}

public enum DeckAdjustment {
    /// A small, transparent curve preference in tier-score points.
    /// This is a heuristic and has no win-rate interpretation.
    public static func bonus(for card: HearthstoneCard, deck: [HearthstoneCard]) -> Double {
        breakdown(for: card, deck: deck).total
    }

    /// Returns the visible score components. Both contributions are scaled down
    /// early in a draft and reach full weight at five picked cards.
    public static func breakdown(for card: HearthstoneCard, deck: [HearthstoneCard]) -> DeckScoreAdjustment {
        guard !deck.isEmpty else {
            return DeckScoreAdjustment(curvePoints: 0, synergyPoints: 0, maturity: 0)
        }
        let target = min(max(card.cost, 1), 7)
        let count = deck.filter { min(max($0.cost, 1), 7) == target }.count
        let expected = Double(deck.count) / 7
        let curve = min(4, max(-4, (expected - Double(count)) * 1.5))
        let tags = Set(card.mechanics + (card.race.map { [$0] } ?? []))
        let references = Set(card.referencedTags)
        let related = deck.filter { other in
            let otherTags = Set(other.mechanics + (other.race.map { [$0] } ?? []))
            return !references.isDisjoint(with: otherTags)
                || !tags.isDisjoint(with: Set(other.referencedTags))
        }.count
        // Early picks still influence the curve, with the heuristic gradually
        // gaining weight as the draft fills. This avoids a flat score through
        // the first several picks while keeping the adjustment bounded.
        let maturity = min(1, Double(deck.count) / 5)
        return DeckScoreAdjustment(
            curvePoints: curve * maturity,
            synergyPoints: min(3, Double(related) * 0.6) * maturity,
            maturity: maturity
        )
    }
}
