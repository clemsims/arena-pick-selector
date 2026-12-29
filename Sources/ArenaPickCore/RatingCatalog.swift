import Foundation

public struct CardRating: Codable, Equatable, Sendable {
    public let cardID: String
    public let name: String
    public let score: Double

    public init(cardID: String, name: String, score: Double) {
        self.cardID = cardID
        self.name = name
        self.score = score
    }
}

public struct RatingCatalog: Codable, Equatable, Sendable {
    public let source: String
    public let season: String?
    public let updatedAt: String?
    public let ratings: [CardRating]

    public init(
        source: String,
        season: String? = nil,
        updatedAt: String? = nil,
        ratings: [CardRating]
    ) {
        self.source = source
        self.season = season
        self.updatedAt = updatedAt
        self.ratings = ratings
    }

    public static func decode(_ data: Data) throws -> RatingCatalog {
        let catalog = try JSONDecoder().decode(RatingCatalog.self, from: data)
        guard !catalog.ratings.isEmpty else {
            throw RatingCatalogError.emptyRatings
        }
        guard catalog.ratings.allSatisfy({
            !$0.cardID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.score.isFinite
        }) else {
            throw RatingCatalogError.invalidRating
        }
        return catalog
    }
}

public enum RatingCatalogError: Error, Equatable {
    case emptyRatings
    case invalidRating
}

public struct RankedOffer: Identifiable, Equatable, Sendable {
    public let id: Int
    public let query: String
    public let rating: CardRating

    public init(id: Int, query: String, rating: CardRating) {
        self.id = id
        self.query = query
        self.rating = rating
    }
}

public enum CardRanker {
    public static func rank(
        offers: [String],
        ratings: [CardRating]
    ) -> [RankedOffer] {
        offers.enumerated().compactMap { index, rawQuery in
            let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else { return nil }
            let normalizedQuery = query.lowercased()

            let match = ratings.first(where: { $0.cardID.lowercased() == normalizedQuery })
                ?? ratings.first(where: { $0.name.lowercased() == normalizedQuery })
            guard let match else { return nil }
            return RankedOffer(id: index, query: query, rating: match)
        }
        .sorted {
            if $0.rating.score == $1.rating.score {
                return $0.id < $1.id
            }
            return $0.rating.score > $1.rating.score
        }
    }
}
