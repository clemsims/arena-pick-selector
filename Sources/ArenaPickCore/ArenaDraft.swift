import Foundation

/// A saved HSTracker draft. Account identifiers are deliberately not decoded.
public struct ArenaDraft: Decodable, Sendable {
    public let picks: [ArenaDraftPick]

    private enum CodingKeys: String, CodingKey { case picks = "Pick" }

    public static func decodeHistory(_ data: Data) throws -> [ArenaDraft] {
        struct History: Decodable { let drafts: [ArenaDraft] }
        return try JSONDecoder().decode(History.self, from: data).drafts
    }

    /// Returns prior picked card IDs for the latest saved offer matching the
    /// visible three-card offer. Nil means the offer is absent from history.
    public static func deckBeforeOffer(_ choices: [String], in drafts: [ArenaDraft]) -> [String]? {
        guard choices.count == 3, Set(choices).count == 3 else { return nil }
        let wanted = Set(choices)
        for draft in drafts.reversed() {
            for index in draft.picks.indices.reversed() {
                let pick = draft.picks[index]
                guard pick.isCardOffer, Set(pick.choices) == wanted else { continue }
                return draft.picks[..<index].compactMap(\.picked)
            }
        }
        return nil
    }
}

public struct ArenaDraftPick: Decodable, Sendable {
    public let choices: [String]
    public let picked: String?
    public let slot: Int?

    private enum CodingKeys: String, CodingKey {
        case choices = "Choices", picked = "Picked", slot = "Slot"
    }

    public var isCardOffer: Bool {
        choices.count == 3 && choices.allSatisfy { !$0.isEmpty }
    }
}
