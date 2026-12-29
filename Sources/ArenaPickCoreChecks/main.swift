import Foundation
import ArenaPickCore

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw CheckFailure(description: message) }
}

private func runChecks() throws {
    try expect(ArenaScreenRegions.isOfferTitle(x: 0.35, y: 0.6), "offer center was excluded")
    try expect(!ArenaScreenRegions.isOfferTitle(x: 0.2, y: 0.53), "card rules text leaked into offer titles")
    try expect(!ArenaScreenRegions.isOfferTitle(x: 0.8, y: 0.85), "deck sidebar leaked into offers")
    try expect(ArenaScreenRegions.offerSlot(x: 0.18, y: 0.62) == 0, "left offer in narrower window"
    )
    try expect(ArenaScreenRegions.offerSlot(x: 0.35, y: 0.62) == 1, "middle offer slot")
    try expect(ArenaScreenRegions.offerSlot(x: 0.52, y: 0.62) == 2, "third offer slot")
    try expect(ArenaScreenRegions.offerSlot(x: 0.78, y: 0.62) == nil, "deck row must not become third offer")
    try expect(ArenaScreenRegions.isDeckTitle(x: 0.78, y: 0.62), "lower deck row at twelve picks")
    try expect(ArenaScreenRegions.isDeckTitle(x: 0.8, y: 0.85), "deck title region was excluded")
    try expect(!ArenaScreenRegions.isDeckTitle(x: 0.5, y: 0.6), "offer title leaked into deck")
    try expect(ArenaScreenRegions.isHeroClassLabel(x: 0.25, y: 0.14), "hero class label region was excluded")
    try expect(ArenaClassDetector.className(from: "GUERRIER") == "warrior",
               "French hero label did not detect Warrior")
    try expect(ArenaClassDetector.className(from: "DEMON HUNTER") == "demon-hunter",
               "English hero label did not detect Demon Hunter")
    let ratings = [
        CardRating(cardID: "A", name: "Alpha", score: 50),
        CardRating(cardID: "B", name: "Beta", score: 90),
        CardRating(cardID: "C", name: "Gamma", score: 90),
    ]
    let ranked = CardRanker.rank(offers: ["Alpha", "B", "Gamma"], ratings: ratings)
    try expect(ranked.map(\.rating.name) == ["Beta", "Gamma", "Alpha"], "score sort or stable tie order failed")
    try expect(ranked.map(\.id) == [1, 2, 0], "offer identity was not preserved")

    let incomplete = CardRanker.rank(offers: ["", "Unknown", " a "], ratings: ratings)
    try expect(incomplete.map(\.rating.name) == ["Alpha"], "blank/unknown offers should be skipped")

    let json = #"{"source":"Local data","season":"Season X","updatedAt":"2026-12-01","ratings":[{"cardID":"A","name":"Alpha","score":75.5}]}"#
    let catalog = try RatingCatalog.decode(Data(json.utf8))
    try expect(catalog.source == "Local data", "source metadata did not decode")
    try expect(catalog.season == "Season X", "season metadata did not decode")
    try expect(catalog.ratings.first?.score == 75.5, "score did not decode")

    do {
        _ = try RatingCatalog.decode(Data(#"{"source":"Empty","ratings":[]}"#.utf8))
        throw CheckFailure(description: "empty catalog should be rejected")
    } catch RatingCatalogError.emptyRatings {
        // Expected validation result.
    }

    let history = #"{"drafts":[{"Player":"ignored","Pick":[{"Choices":["A","B","C"],"Picked":"B","Slot":1},{"Choices":["D"],"Slot":2}]}]}"#
    let drafts = try ArenaDraft.decodeHistory(Data(history.utf8))
    try expect(drafts.count == 1, "draft history count failed")
    try expect(drafts[0].picks.filter(\.isCardOffer).count == 1, "non-card offers should be excluded")
    try expect(drafts[0].picks[0].picked == "B", "picked card did not decode")
    try expect(drafts[0].picks[0].choices == ["A", "B", "C"], "offer order was lost")
    let historyWithCurrent = try ArenaDraft.decodeHistory(Data(#"{"drafts":[{"Pick":[{"Choices":["A","B","C"],"Picked":"B","Slot":1},{"Choices":["D","E","F"],"Picked":null,"Slot":2}]}]}"#.utf8))
    try expect(ArenaDraft.deckBeforeOffer(["D", "E", "F"], in: historyWithCurrent) == ["B"],
               "matching HSTracker offer did not recover prior picks")
    try expect(ArenaDraft.deckBeforeOffer(["X", "Y", "Z"], in: historyWithCurrent) == nil,
               "unmatched offer should not reuse a stale draft deck")

    let response = #"{"data":{"A":{"arenasmith":{"score":50},"arenasmith_dyn":{"score":"82.5"}},"B":{"arenasmith":{"score":"61"}},"C":{"arenasmith":{"score":null}}}}"#
    let imported = try ArenaResponseImport.decode(Data(response.utf8))
    try expect(imported.ratings.map(\.score) == [82.5, 61], "dynamic score fallback failed")
    try expect(imported.ratings.map(\.cardID) == ["A", "B"], "unscored cards should be omitted")

    let html = #"<section class="tab tierlist mage active"><dl class="card score_80"><dt data-card-image="https://example.org/A.webp">Alpha</dt><dd class="score score_80">80</dd></dl></section>"#
    let tiers = try HearthArenaTierList.parse(html)
    try expect(tiers["mage"]?["A"] == 80, "tier list parsing failed")
    let aliasTiers = ["warrior": ["UNG_072": 72.0]]
    try expect(HearthArenaScoreLookup.score(cardID: "Core_UNG_072", cardClass: "warrior", tiers: aliasTiers) == 72,
               "Core reprint ID did not resolve through the base tier-list ID")
    try expect(HearthArenaScoreLookup.score(cardID: "UNG_072", cardClass: "warrior", tiers: aliasTiers) == 72,
               "exact tier-list ID lookup failed")
    try expect(HearthArenaScoreLookup.score(cardID: "CORE_UNG_072", cardClass: "warrior", tiers: aliasTiers) == 72,
               "uppercase CORE reprint ID did not resolve through the base tier-list ID")
    try expect(HearthArenaScoreLookup.score(cardID: "Core_UNG_072", cardClass: "mage", tiers: aliasTiers) == nil,
               "class-specific tier lookup leaked a score across classes")
    let card = HearthstoneCard(id: "A", name: "Alpha", cost: 2)
    let deck = Array(repeating: HearthstoneCard(id: "B", name: "Beta", cost: 5), count: 7)
    try expect(DeckAdjustment.bonus(for: card, deck: deck) > 0, "curve adjustment failed")
    let earlyDeck = [
        HearthstoneCard(id: "D1", name: "Four One", cost: 4),
        HearthstoneCard(id: "D2", name: "Four Two", cost: 4),
        HearthstoneCard(id: "D3", name: "Six", cost: 6),
        HearthstoneCard(id: "D4", name: "Eight", cost: 8),
    ]
    try expect(DeckAdjustment.bonus(for: HearthstoneCard(id: "ONE", name: "One Drop", cost: 1), deck: earlyDeck) > 0,
               "early picks did not affect the curve score")
    try expect(DeckAdjustment.bonus(for: card, deck: []) == 0, "empty deck adjustment should stay zero")
    let tagged = HearthstoneCard(id: "T", name: "Tagged", cost: 2, referencedTags: ["BEAST"])
    let beast = HearthstoneCard(id: "B", name: "Beast", cost: 5, race: "BEAST")
    let beasts = Array(repeating: beast, count: 7)
    try expect(DeckAdjustment.bonus(for: tagged, deck: beasts) > DeckAdjustment.bonus(for: card, deck: beasts),
               "tag synergy adjustment failed")
    try expect(DeckAdjustment.bonus(for: tagged, deck: []) == 0, "empty deck should not adjust")
    let emptyBreakdown = DeckAdjustment.breakdown(for: card, deck: [])
    try expect(emptyBreakdown.curvePoints == 0 && emptyBreakdown.synergyPoints == 0 && emptyBreakdown.maturity == 0,
               "empty deck score breakdown should be zeroed")
    let fivePickBreakdown = DeckAdjustment.breakdown(for: card, deck: Array(earlyDeck.prefix(4)) + [beast])
    try expect(fivePickBreakdown.maturity == 1, "deck score maturity should reach full weight at five picks")
    try expect(abs(fivePickBreakdown.total - DeckAdjustment.bonus(for: card, deck: Array(earlyDeck.prefix(4)) + [beast])) < 0.0001,
               "score breakdown components did not equal the adjustment total")
    let log = """
    DraftManager.OnBegin - Got new draft deck with ID: 123
    DraftManager.OnChoices() - Begin new choices, count=3
    DraftManager.OnChoices() - option=0 cardId=A
    DraftManager.OnChoices() - option=1 cardId=B
    DraftManager.OnChoices() - option=2 cardId=C
    Client chooses: Beta (B)
    DraftManager.OnChoicesAndContents - Draft Deck ID: 123
    DraftManager.OnChoicesAndContents - Draft deck contains card A
    DraftManager.OnChoicesAndContents - Draft deck contains card A
    """
    try expect(ArenaLogSnapshot.latestDraftID(in: log) == "123", "draft ID was not parsed")
    try expect(ArenaLogSnapshot.latestOffer(in: log) == nil, "picked offer was incorrectly left live")
    try expect(ArenaLogSnapshot.pickedCardIDs(in: log) == ["B"], "picked card event was not parsed")
    let activeOfferLog = """
    DraftManager.OnBegin - Got new draft deck with ID: 456
    DraftManager.OnChoices() - Begin new choices, count=3
    DraftManager.OnChoices() - option=0 cardId=A
    DraftManager.OnChoices() - option=1 cardId=B
    DraftManager.OnChoices() - option=2 cardId=C
    """
    try expect(ArenaLogSnapshot.latestOffer(in: activeOfferLog) == ["A", "B", "C"],
               "three offered cards were not parsed in choice order")
    let consecutiveDrafts = """
    DraftManager.OnBegin - Got new draft deck with ID: 455
    Client chooses: Old Card (OLD_1)
    DraftManager.OnBegin - Got new draft deck with ID: 456
    Client chooses: Warrior Hero (HERO_01)
    Client chooses: Beta (B)
    """
    try expect(ArenaLogSnapshot.pickedCardIDs(in: consecutiveDrafts) == ["B"],
               "old-draft and hero choices leaked into the accrued card picks")
    try expect(ArenaLogSnapshot.latest(in: log) == ["A", "A"], "draft log parsing failed")
    try expect(CardNameMatcher.editDistanceAtMostOne("Grommash Hurlenfer", "Grommash Hurlenfer") == 0,
               "exact title match failed")
    try expect(CardNameMatcher.editDistanceAtMostOne("Grommash Hurlenfe", "Grommash Hurlenfer") == 1,
               "single OCR character miss was not tolerated")
    try expect(CardNameMatcher.editDistanceAtMostOne("Odyn Warrior", "Odyn, le Primat désigné") == 2,
               "dissimilar title should not fuzzy match")
    try expect(CardNameMatcher.normalize("Lo’Gosh, le combattant") == "logoshlecombattant",
               "French accents and punctuation were not normalized")
    try expect(CardNameMatcher.normalize("T0ut0u") == CardNameMatcher.normalize("Toutou"),
               "OCR O/zero confusions in stylized card names were not normalized")
    try expect(CardNameMatcher.bestMatch("Toutou", candidates: ["T0ut0u"]) == "T0ut0u",
               "French OCR title did not resolve the stylized T0ut0u card")
    try expect(CardNameMatcher.bestMatch("Grommash Hurlenfe", candidates: ["Grommash Hurlenfer"]) == "Grommash Hurlenfer",
               "unambiguous French OCR typo did not resolve")
    try expect(CardNameMatcher.bestMatch("Grommash Hurlenfe", candidates: ["Grommash Hurlenfer", "Grommash Hurlenfet"]) == nil,
               "ambiguous French OCR title should be rejected")
    if let path = ProcessInfo.processInfo.environment["ARENA_TIERLIST_FIXTURE"] {
        let actual = try HearthArenaTierList.parse(String(contentsOfFile: path, encoding: .utf8))
        try expect(actual.count >= 10 && (actual["mage"]?.count ?? 0) > 100, "public tier list changed")
        try expect(HearthArenaScoreLookup.score(cardID: "Core_UNG_072", cardClass: "warrior", tiers: actual) == 72,
                   "cached live Warrior tier did not resolve the Core reprint ID to score 72")
        try expect(HearthArenaScoreLookup.score(cardID: "BE_044", cardClass: "warrior", tiers: actual) == 87,
                   "cached live Warrior tier did not resolve T0ut0u to score 87")
        try expect(HearthArenaScoreLookup.score(cardID: "CORE_CS2_108", cardClass: "warrior", tiers: actual) == 72,
                   "cached live Warrior tier did not resolve uppercase CORE Execution to score 72")
        print("Public tier list parsed: \(actual.count) sections")
    }

    print("ArenaPickCore checks passed")
}

do {
    try runChecks()
} catch {
    fputs("ArenaPickCore check failed: \(error)\n", stderr)
    exit(EXIT_FAILURE)
}
