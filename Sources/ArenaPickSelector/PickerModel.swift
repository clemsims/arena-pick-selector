import Combine
import Foundation
import ArenaPickCore

@MainActor
final class PickerModel: ObservableObject {
    @Published var offers: [String] = [
        "Preview Ember",
        "Preview Tide",
        "Preview Grove",
    ]
    @Published private(set) var catalog: RatingCatalog
    @Published private(set) var sourceLabel: String
    @Published private(set) var isPreviewData: Bool
    @Published var importError: String?
    @Published private(set) var draftPicks: [ArenaDraftPick] = []
    @Published private(set) var draftIndex = 0
    @Published private(set) var draftStatus: String?

    private var followTimer: Timer?
    private var lastHistoryData: Data?
    @Published private(set) var isFollowing = false

    private var historyURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/HSTracker/ArenaLastDrafts.json")
    }

    func loadSavedDraft() {
        do {
            let data = try Data(contentsOf: historyURL)
            guard data != lastHistoryData else { return }
            let drafts = try ArenaDraft.decodeHistory(data)
            let picks = (drafts.last?.picks ?? []).filter(\.isCardOffer)
            guard !picks.isEmpty else {
                draftStatus = "No three-card offers found in the saved draft."
                return
            }
            lastHistoryData = data
            draftPicks = picks
            draftIndex = picks.count - 1
            showDraftPick()
        } catch {
            draftStatus = "Could not read HSTracker history: \(error.localizedDescription)"
        }
    }

    func moveDraftPick(by delta: Int) {
        let next = draftIndex + delta
        guard draftPicks.indices.contains(next) else { return }
        draftIndex = next
        showDraftPick()
    }

    private func showDraftPick() {
        guard draftPicks.indices.contains(draftIndex) else { return }
        offers = draftPicks[draftIndex].choices
        draftStatus = "Saved offer \(draftIndex + 1) of \(draftPicks.count)"
    }

    func toggleFollowing() {
        isFollowing.toggle()
        if isFollowing {
            loadSavedDraft()
            followTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.loadSavedDraft() }
            }
        } else {
            followTimer?.invalidate()
            followTimer = nil
        }
    }

    init() {
        catalog = Self.previewCatalog
        sourceLabel = "Preview only · example values, not Hearthstone data"
        isPreviewData = true
    }

    var rankedOffers: [RankedOffer] {
        CardRanker.rank(offers: offers, ratings: catalog.ratings)
    }

    var firstChoice: RankedOffer? {
        rankedOffers.count == 3 && !isPreviewData ? rankedOffers.first : nil
    }

    var unmatchedOffers: [String] {
        let matched = Set(rankedOffers.map(\.id))
        return offers.enumerated().filter { !matched.contains($0.offset) }
            .map { $0.element.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    func importCatalog(data: Data, fileName: String) {
        do {
            if let decoded = try? RatingCatalog.decode(data) {
                catalog = decoded
            } else {
                catalog = try ArenaResponseImport.decode(data)
            }
            isPreviewData = false
            let season = catalog.season.map { " · \($0)" } ?? ""
            let updated = catalog.updatedAt.map { " · data updated \($0)" } ?? ""
            sourceLabel = "\(catalog.source)\(season)\(updated) · imported from \(fileName)"
            importError = nil
        } catch {
            importError = "Could not read ratings: \(error.localizedDescription)"
        }
    }

    private static let previewCatalog = RatingCatalog(
        source: "Preview example",
        season: "not a real season",
        updatedAt: nil,
        ratings: [
            CardRating(cardID: "PREVIEW_EMBER", name: "Preview Ember", score: 70),
            CardRating(cardID: "PREVIEW_TIDE", name: "Preview Tide", score: 86),
            CardRating(cardID: "PREVIEW_GROVE", name: "Preview Grove", score: 77),
        ]
    )
}
