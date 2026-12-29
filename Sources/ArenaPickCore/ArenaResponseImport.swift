import Foundation

/// Imports a user-provided Arena card-pick response without contacting a service.
public enum ArenaResponseImport {
    private struct Response: Decodable {
        let data: [String: Entry]
    }

    private struct Entry: Decodable {
        let arenasmith: Score?
        let arenasmith_dyn: Score?
    }

    private struct Score: Decodable {
        let score: Double?

        private enum CodingKeys: String, CodingKey { case score }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            if let number = try? values.decode(Double.self, forKey: .score) {
                score = number.isFinite ? number : nil
            } else if let string = try? values.decode(String.self, forKey: .score),
                      let number = Double(string), number.isFinite {
                score = number
            } else {
                score = nil
            }
        }
    }

    public static func decode(_ data: Data) throws -> RatingCatalog {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let ratings = response.data.compactMap { id, entry -> CardRating? in
            guard !id.isEmpty, let score = entry.arenasmith_dyn?.score ?? entry.arenasmith?.score else {
                return nil
            }
            return CardRating(cardID: id, name: id, score: score)
        }.sorted { $0.cardID < $1.cardID }
        guard !ratings.isEmpty else { throw RatingCatalogError.emptyRatings }
        return RatingCatalog(source: "Imported Arena response · freshness unknown", ratings: ratings)
    }
}
