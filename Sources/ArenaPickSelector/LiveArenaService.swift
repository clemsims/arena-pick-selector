import AppKit
import ArenaPickCore
@preconcurrency import ScreenCaptureKit
@preconcurrency import Vision

private enum CardTitleLanguage: Hashable {
    case english, french
}

enum LiveDisplayLanguage: String, CaseIterable, Identifiable {
    case automatic, english, french
    var id: String { rawValue }
}

@MainActor
final class LiveArenaService: ObservableObject {
    @Published private(set) var status = "Loading public card data and tier list."
    @Published private(set) var sourceDate = "Unavailable"
    @Published private(set) var refreshWarning: String?
    @Published var selectedClass = UserDefaults.standard.string(forKey: "arenaClass") ?? "mage" {
        didSet {
            UserDefaults.standard.set(selectedClass, forKey: "arenaClass")
            if !applyingDetectedClass {
                classWasAutoDetected = false
                manualClassOverride = true
            }
        }
    }
    @Published private(set) var classWasAutoDetected = false
    @Published var languageMode = LiveDisplayLanguage(rawValue: UserDefaults.standard.string(forKey: "liveLanguageMode") ?? "automatic") ?? .automatic {
        didSet { UserDefaults.standard.set(languageMode.rawValue, forKey: "liveLanguageMode") }
    }
    @Published private(set) var offers: [HearthstoneCard] = []
    @Published private(set) var offerSlots: [HearthstoneCard?] = [nil, nil, nil]
    @Published private(set) var offerQueries = ["", "", ""]
    private var editedSlots: Set<Int> = []
    private var lastObservedDeckCount: Int?
    private let slotCenters = [0.208, 0.385, 0.562]
    private var lastOCRCandidateIDs: [String?] = [nil, nil, nil]
    private var OCRCandidateStreaks = [0, 0, 0]
    @Published private(set) var deck: [HearthstoneCard] = []
    @Published private(set) var scanning = false
    @Published private(set) var frenchAutoDetected = UserDefaults.standard.bool(forKey: "liveFrenchAutoDetected")
    @Published var manualQueries = ["", "", ""]
    @Published var missingOfferQuery = ""
    @Published private(set) var manualFallbackCard: HearthstoneCard?
    @Published private(set) var gameFrame: CGRect?
    @Published private(set) var offerAnchors: [String: CGPoint] = [:]
    private var cards: [String: HearthstoneCard] = [:]
    private var names: [String: [HearthstoneCard]] = [:]
    private var nameLocales: [String: Set<CardTitleLanguage>] = [:]
    private var frenchNamesByID: [String: String] = [:]
    private var tiers: [String: [String: Double]] = [:]
    private var scanTask: Task<Void, Never>?
    @Published private var recordedSignature: [String] = []
    private var lastLogDeck: [String]?
    private var pendingLogDeck: [String]?
    private var lastHeroSession: String?
    private var lastLogDraftSignature: String? = UserDefaults.standard.string(forKey: "liveDraftSignature")
    private var lastLoggedPicks = UserDefaults.standard.stringArray(forKey: "liveLoggedPicks") ?? []
    private var latestLoggedOffers: [String]?
    private let defaults = UserDefaults.standard
    private var manualFallbackDeckCount: Int?
    private var applyingDetectedClass = false
    private var manualClassOverride = false

    var frenchDisplay: Bool {
        switch languageMode {
        case .automatic: frenchAutoDetected
        case .english: false
        case .french: true
        }
    }

    var automaticLanguageLabel: String {
        frenchAutoDetected ? "Auto · Français" : "Auto · English"
    }

    var classSelectionHint: String {
        if classWasAutoDetected {
            return frenchDisplay ? "Détectée du journal d’arène · modifiable" : "Detected from Arena log · editable"
        }
        return frenchDisplay ? "Sélection manuelle" : "Manual selection"
    }

    static let classes = ["death-knight", "demon-hunter", "druid", "hunter", "mage",
                          "paladin", "priest", "rogue", "shaman", "warlock", "warrior"]

    func refresh() async {
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent("ArenaPickSelector", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let cardData = try await Self.cachedDownload(
                "https://api.hearthstonejson.com/v1/latest/enUS/cards.collectible.json",
                to: folder.appendingPathComponent("cards.json"))
            let decoded = try JSONDecoder().decode([HearthstoneCard].self, from: cardData)
            cards = Dictionary(decoded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            names = Dictionary(grouping: decoded, by: { Self.normalize($0.name) })
            nameLocales = [:]
            for card in decoded {
                nameLocales[Self.normalize(card.name), default: []].insert(.english)
            }
            frenchNamesByID = [:]
            if let french = try? await Self.cachedDownload(
                "https://api.hearthstonejson.com/v1/latest/frFR/cards.collectible.json",
                to: folder.appendingPathComponent("cards-fr.json")),
               let localized = try? JSONDecoder().decode([HearthstoneCard].self, from: french) {
                for card in localized {
                    if let original = cards[card.id] {
                        let key = Self.normalize(card.name)
                        names[key, default: []].append(original)
                        nameLocales[key, default: []].insert(.french)
                        frenchNamesByID[card.id] = card.name
                    }
                }
            }
            deck = (defaults.stringArray(forKey: "liveDeck") ?? []).compactMap { cards[$0] }
            let tierURL = folder.appendingPathComponent("tierlist.html")
            let data = try await Self.cachedDownload("https://www.heartharena.com/tierlist", to: tierURL)
            guard let html = String(data: data, encoding: .utf8) else { throw RatingCatalogError.invalidRating }
            tiers = try HearthArenaTierList.parse(html)
            let date = try tierURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            sourceDate = date?.formatted(date: .abbreviated, time: .shortened) ?? "Unknown"
            let cardDate = try folder.appendingPathComponent("cards.json")
                .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            let oldest = [date, cardDate].compactMap { $0 }.min()
            if let oldest, Date().timeIntervalSince(oldest) > 7 * 24 * 60 * 60 {
                refreshWarning = "Card or tier data is over 7 days old. Check your connection and use Refresh data."
            } else {
                refreshWarning = nil
            }
            status = refreshWarning ?? "Ready · \(cards.count) cards · HearthArena tier list loaded"
        } catch {
            status = "Data refresh failed: \(error.localizedDescription)"
            refreshWarning = "Refresh failed. Previously cached data may be in use."
        }
    }

    private static func cachedDownload(_ url: String, to file: URL) async throws -> Data {
        if let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           Date().timeIntervalSince(date) < 86400, let data = try? Data(contentsOf: file) {
            return data
        }
        do {
            var request = URLRequest(url: URL(string: url)!)
            request.timeoutInterval = 30
            request.setValue("ArenaPickSelector/0.1 (personal macOS overlay)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            try data.write(to: file, options: .atomic)
            return data
        } catch {
            if let data = try? Data(contentsOf: file) { return data }
            throw error
        }
    }

    nonisolated static func normalize(_ text: String) -> String {
        CardNameMatcher.normalize(text)
    }

    private func titleMatch(_ text: String, requiresScore: Bool = false) -> (distance: Int, card: HearthstoneCard, language: CardTitleLanguage?)? {
        let key = Self.normalize(text)
        guard key.count >= 5 else { return nil }
        if let candidates = names[key],
           let card = candidates.first(where: { !requiresScore || baseScore($0) != nil }) {
            return (0, card, detectedLanguage(for: key))
        }
        guard key.count >= 9 else { return nil }
        var bestCard: HearthstoneCard?
        var bestName: String?
        var bestDistance = 2
        var ambiguous = false
        for (name, candidates) in names {
            guard abs(name.count - key.count) <= 1,
                  let card = candidates.first(where: { !requiresScore || baseScore($0) != nil }) else { continue }
            let distance = CardNameMatcher.editDistanceAtMostOne(key, name)
            guard distance == 1 else { continue }
            if distance < bestDistance {
                bestDistance = distance
                bestCard = card
                bestName = name
                ambiguous = false
            } else if distance == bestDistance && bestCard?.id != card.id {
                ambiguous = true
            } else if distance == bestDistance && bestCard?.id == card.id && bestName != name {
                bestName = nil
            }
        }
        guard !ambiguous, let bestCard else { return nil }
        return (bestDistance, bestCard, bestName.flatMap { detectedLanguage(for: $0) })
    }

    func displayName(_ card: HearthstoneCard) -> String {
        frenchDisplay ? (frenchNamesByID[card.id] ?? card.name) : card.name
    }

    func localizedClassName(_ name: String) -> String {
        guard frenchDisplay else { return name.replacingOccurrences(of: "-", with: " ").capitalized }
        return ["death-knight": "Chevalier de la mort", "demon-hunter": "Chasseur de démons",
                "druid": "Druide", "hunter": "Chasseur", "mage": "Mage", "paladin": "Paladin",
                "priest": "Prêtre", "rogue": "Voleur", "shaman": "Chaman", "warlock": "Démoniste",
                "warrior": "Guerrier"][name] ?? name.capitalized
    }

    private func detectedLanguage(for key: String) -> CardTitleLanguage? {
        guard let locales = nameLocales[key], locales.count == 1 else { return nil }
        return locales.first
    }

    func baseScore(_ card: HearthstoneCard) -> Double? {
        HearthArenaScoreLookup.score(cardID: card.id, cardClass: selectedClass, tiers: tiers)
    }

    func adjustedScore(_ card: HearthstoneCard) -> Double? {
        baseScore(card).map { $0 + scoreAdjustment(for: card).total }
    }

    func scoreAdjustment(for card: HearthstoneCard) -> DeckScoreAdjustment {
        DeckAdjustment.breakdown(for: card, deck: deck)
    }

    func cardSuggestions(for query: String) -> [HearthstoneCard] {
        let key = Self.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard key.count >= 2 else { return [] }
        return cards.values.compactMap { card -> (Int, HearthstoneCard)? in
            let english = Self.normalize(card.name)
            let french = Self.normalize(frenchNamesByID[card.id] ?? "")
            let cardID = Self.normalize(card.id)
            let names = [english, french].filter { !$0.isEmpty }
            if names.contains(key) { return (0, card) }
            if names.contains(where: { $0.hasPrefix(key) }) { return (1, card) }
            if names.contains(where: { $0.contains(key) }) || cardID.contains(key) { return (2, card) }
            return nil
        }
        .sorted {
            if $0.0 != $1.0 { return $0.0 < $1.0 }
            return displayName($0.1).localizedStandardCompare(displayName($1.1)) == .orderedAscending
        }
        .prefix(8)
        .map { $0.1 }
    }

    func useManualFallback(_ card: HearthstoneCard) {
        guard scanning, offers.count < 3 else { return }
        manualFallbackCard = card
        manualFallbackDeckCount = deck.count
        missingOfferQuery = ""
        status = frenchDisplay
            ? "Carte ajoutée manuellement aux offres en attente de l’OCR : \(displayName(card))"
            : "Manually filled missing OCR offer: \(displayName(card))"
    }

    func isManualFallback(_ card: HearthstoneCard) -> Bool {
        manualFallbackCard?.id == card.id
    }

    var sortedOffers: [HearthstoneCard] {
        offers.sorted { (adjustedScore($0) ?? -.infinity) > (adjustedScore($1) ?? -.infinity) }
    }

    var currentOfferRecorded: Bool {
        !offers.isEmpty && offers.map(\.id) == recordedSignature
    }

    func markPicked(_ card: HearthstoneCard) {
        guard !currentOfferRecorded, offers.contains(where: { $0.id == card.id }) else { return }
        recordedSignature = offers.map(\.id)
        deck.append(card)
        defaults.set(deck.map(\.id), forKey: "liveDeck")
        status = frenchDisplay
            ? "Choix enregistré : \(displayName(card)) · \(deck.count) cartes dans le deck"
            : "Recorded \(displayName(card)) · \(deck.count) cards in deck"
    }

    func resetDeck() {
        deck = []
        recordedSignature = []
        defaults.removeObject(forKey: "liveDeck")
    }

    func editOffer(_ index: Int, query: String) {
        guard offerQueries.indices.contains(index) else { return }
        offerQueries[index] = query
        editedSlots.insert(index)
        let key = Self.normalize(query)
        if key.isEmpty {
            offerSlots[index] = nil
            publishSlots()
        } else if let card = cards[query.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()]
                    ?? names[key]?.first {
            setOffer(index, card: card)
        } else {
            offerSlots[index] = nil
            publishSlots()
        }
    }

    func setOffer(_ index: Int, card: HearthstoneCard) {
        guard offerSlots.indices.contains(index) else { return }
        editedSlots.insert(index)
        offerQueries[index] = displayName(card)
        offerSlots[index] = card
        publishSlots()
    }

    private func publishSlots() {
        let resolved = offerSlots.compactMap { $0 }
        if offers.map(\.id) != resolved.map(\.id) { offers = resolved }
        var anchors: [String: CGPoint] = [:]
        for index in offerSlots.indices {
            if let card = offerSlots[index] {
                anchors[card.id] = CGPoint(x: slotCenters[index], y: 0.62)
            }
        }
        if offerAnchors != anchors { offerAnchors = anchors }
    }

    private func clearOfferSlots() {
        offerSlots = [nil, nil, nil]
        offerQueries = ["", "", ""]
        editedSlots = []
        publishSlots()
    }

    func compareManualOffers() {
        let matches = manualQueries.compactMap { query -> HearthstoneCard? in
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return cards[trimmed.uppercased()]
                ?? names[Self.normalize(trimmed)]?.first(where: { baseScore($0) != nil })
        }
        guard matches.count == 3 else {
            status = frenchDisplay
                ? "Saisissez trois noms de carte reconnus ou leurs identifiants."
                : "Enter three recognized card names or IDs for the selected class."
            return
        }
        stopScanning()
        let frenchCount = manualQueries.filter { detectedLanguage(for: Self.normalize($0)) == .french }.count
        let englishCount = manualQueries.filter { detectedLanguage(for: Self.normalize($0)) == .english }.count
        if frenchCount != englishCount, frenchCount + englishCount > 0 {
            updateDetectedLanguage(isFrench: frenchCount > englishCount)
        }
        offers = matches
        recordedSignature = []
        status = frenchDisplay ? "Cartes saisies · scores prêts" : "Manual offers matched · scores ready"
    }

    func startScanning() {
        guard !scanning else { return }
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            guard CGPreflightScreenCaptureAccess() else {
                status = frenchDisplay
                    ? "Autorisez l’enregistrement de l’écran pour lancer l’analyse."
                    : "Allow Screen Recording to start the live scan."
                return
            }
        }
        scanning = true
        scanTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.scanOnce()
                // Refresh offers and deck-dependent scores promptly after a pick.
                // OCR work itself is awaited above, so this is roughly a one-second
                // idle gap rather than a multi-second fixed polling delay.
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    func stopScanning() {
        scanTask?.cancel()
        scanTask = nil
        scanning = false
        status = frenchDisplay ? "Analyse arrêtée." : "Screen scanning stopped."
    }

    private func scanOnce() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let window = content.windows.filter({
                $0.owningApplication?.applicationName.lowercased() == "hearthstone" && $0.frame.width > 400
            }).max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else {
                gameFrame = nil
                status = frenchDisplay ? "En attente de la fenêtre Hearthstone." : "Waiting for the Hearthstone window."
                return
            }
            gameFrame = window.frame
            latestLoggedOffers = nil
            syncDraftLog()
            if manualFallbackDeckCount != nil && manualFallbackDeckCount != deck.count {
                manualFallbackCard = nil
                manualFallbackDeckCount = nil
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let config = SCStreamConfiguration()
            config.width = Int(window.frame.width * 2)
            config.height = Int(window.frame.height * 2)
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            let lines = try await Task.detached { try Self.recognize(image) }.value
            guard !Task.isCancelled else { return }
            if let classLabel = lines.first(where: { ArenaScreenRegions.isHeroClassLabel(x: $0.1, y: $0.2) }),
               let detectedClass = ArenaClassDetector.className(from: classLabel.0) {
                applyDetectedClass(detectedClass)
            }
            syncVisibleDeck(from: lines)
            if let previous = lastObservedDeckCount, previous != deck.count {
                clearOfferSlots()
            }
            lastObservedDeckCount = deck.count
            var candidates: [Int: (distance: Int, y: Double, card: HearthstoneCard, language: CardTitleLanguage?)] = [:]
            for (text, x, y) in lines {
                guard let slot = ArenaScreenRegions.offerSlot(x: x, y: y),
                      let match = titleMatch(text) else { continue }
                if let old = candidates[slot],
                   old.distance < match.distance ||
                    (old.distance == match.distance && abs(old.y - 0.62) <= abs(y - 0.62)) { continue }
                candidates[slot] = (match.distance, y, match.card, match.language)
            }
            // Manual overrides belong to one offer set. If at least two
            // independently located titles change, this is a new pick screen,
            // so release old overrides and let OCR populate all three fields.
            for index in 0..<3 {
                let currentCandidate = candidates[index]?.card.id
                if currentCandidate != nil && currentCandidate == lastOCRCandidateIDs[index] {
                    OCRCandidateStreaks[index] += 1
                } else {
                    lastOCRCandidateIDs[index] = currentCandidate
                    OCRCandidateStreaks[index] = currentCandidate == nil ? 0 : 1
                }
            }
            let changedSlots = candidates.reduce(into: 0) { count, entry in
                let (index, candidate) = entry
                if let current = offerSlots[index], current.id != candidate.card.id { count += 1 }
            }
            if changedSlots >= 2 { editedSlots.removeAll() }
            for index in editedSlots {
                if let candidate = candidates[index], candidate.card.id != offerSlots[index]?.id,
                   OCRCandidateStreaks[index] >= 3 {
                    editedSlots.remove(index)
                }
            }
            var frenchVotes = 0
            var englishVotes = 0
            for index in 0..<3 where !editedSlots.contains(index) {
                guard let match = candidates[index] else { continue }
                if offerSlots[index]?.id != match.card.id {
                    offerSlots[index] = match.card
                    offerQueries[index] = displayName(match.card)
                }
                if match.language == .french { frenchVotes += 1 }
                if match.language == .english { englishVotes += 1 }
            }
            publishSlots()
            if frenchVotes != englishVotes, frenchVotes + englishVotes > 0 {
                updateDetectedLanguage(isFrench: frenchVotes > englishVotes)
            }
            if offers.count == 3 {
                syncHSTrackerDeck(for: offers.map(\.id))
                if offers.map(\.id) != recordedSignature { recordedSignature = [] }
            }
            status = frenchDisplay
                ? "Analyse active · \(offers.count)/3 cartes reconnues"
                : "Scanning · \(offers.count)/3 cards recognized"

        } catch {
            status = frenchDisplay
                ? "Échec de la capture d’écran : \(error.localizedDescription)"
                : "Screen capture failed: \(error.localizedDescription)"
        }
    }

    private func syncVisibleDeck(from lines: [(String, Double, Double)]) {
        let expected = lines.compactMap { text, x, _ -> Int? in
            guard x >= 0.70 else { return nil }
            let digits = text.filter { $0.isNumber || $0 == "/" }
            guard let slash = digits.firstIndex(of: "/"),
                  let count = Int(digits[..<slash]), digits[digits.index(after: slash)...].contains("30") else { return nil }
            return count
        }.first
        guard let expected, expected > 0 else { return }
        if let previous = lastObservedDeckCount, previous != expected {
            editedSlots.removeAll()
            offerQueries = offerSlots.map { $0.map(displayName) ?? "" }
        }
        lastObservedDeckCount = expected
        let visible = lines.compactMap { text, x, y -> (Double, HearthstoneCard)? in
            guard ArenaScreenRegions.isDeckTitle(x: x, y: y),
                  let match = titleMatch(text, requiresScore: false) else { return nil }
            return (y, match.card)
        }.sorted { $0.0 > $1.0 }
        // Only commit a complete visible list. Partial OCR must not erase a valid deck.
        guard visible.count == expected else { return }
        let ids = visible.map { $0.1.id }
        guard ids.allSatisfy({ cards[$0] != nil }) else { return }
        deck = ids.compactMap { cards[$0] }
        defaults.set(ids, forKey: "liveDeck")
    }

    private func syncDraftLog() {
        let root = URL(fileURLWithPath: "/Applications/Hearthstone/Logs", isDirectory: true)
        guard let sessions = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil),
              let session = sessions.filter({ $0.lastPathComponent.hasPrefix("Hearthstone_") })
                .max(by: { $0.lastPathComponent < $1.lastPathComponent }) else { return }
        for file in ["Arena.log", "Hearthstone.log"] {
            guard let handle = try? FileHandle(forReadingFrom: session.appendingPathComponent(file)) else { continue }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd() else { continue }
            try? handle.seek(toOffset: size > 2_000_000 ? size - 2_000_000 : 0)
            guard let data = try? handle.readToEnd() else { continue }
            let log = String(decoding: data, as: UTF8.self)
            if file == "Arena.log", let hero = ArenaLogSnapshot.heroClass(in: log) {
                let signature = session.lastPathComponent + ":" + hero
                if lastHeroSession != signature {
                    manualClassOverride = false
                    applyingDetectedClass = true
                    selectedClass = hero
                    applyingDetectedClass = false
                    classWasAutoDetected = true
                    lastHeroSession = signature
                }
            }
            if file == "Arena.log" {
                if let draftID = ArenaLogSnapshot.latestDraftID(in: log) {
                    let signature = session.lastPathComponent + ":" + draftID
                    let picks = ArenaLogSnapshot.pickedCardIDs(in: log)
                    latestLoggedOffers = ArenaLogSnapshot.latestOffer(in: log)
                    if lastLogDraftSignature == nil {
                        // First run of this build. Preserve the persisted/visible
                        // deck and use current log picks as our replay baseline.
                        lastLoggedPicks = picks
                    } else if lastLogDraftSignature != signature {
                        deck = []
                        lastLogDeck = nil
                        pendingLogDeck = nil
                        lastLoggedPicks = picks
                        if !picks.isEmpty, picks.allSatisfy({ cards[$0] != nil }) {
                            deck = picks.compactMap { cards[$0] }
                            defaults.set(deck.map(\.id), forKey: "liveDeck")
                        } else {
                            defaults.set([String](), forKey: "liveDeck")
                        }
                    } else if picks.starts(with: lastLoggedPicks) {
                        let newIDs = picks.dropFirst(lastLoggedPicks.count)
                        if newIDs.allSatisfy({ cards[$0] != nil }) {
                            deck.append(contentsOf: newIDs.compactMap { cards[$0] })
                            defaults.set(deck.map(\.id), forKey: "liveDeck")
                        }
                        lastLoggedPicks = picks
                    } else {
                        // A log rollover or partial history resets the cursor.
                        lastLoggedPicks = picks
                    }
                    lastLogDraftSignature = signature
                    defaults.set(signature, forKey: "liveDraftSignature")
                    defaults.set(lastLoggedPicks, forKey: "liveLoggedPicks")
                }
            }
            guard
                  let ids = ArenaLogSnapshot.latest(in: log), ids != lastLogDeck,
                  ids.allSatisfy({ cards[$0] != nil }) else { continue }
            // A header may arrive before its contents. Keep the existing deck until cards arrive.
            guard !ids.isEmpty else { continue }
            guard pendingLogDeck == ids else {
                pendingLogDeck = ids
                continue
            }
            lastLogDeck = ids
            pendingLogDeck = nil
            deck = ids.compactMap { cards[$0] }
            defaults.set(ids, forKey: "liveDeck")
            return
        }
    }

    nonisolated private static func recognize(_ image: CGImage) throws -> [(String, Double, Double)] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["fr-FR", "en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap {
            guard let text = $0.topCandidates(1).first?.string else { return nil }
            return (text, Double($0.boundingBox.midX), Double($0.boundingBox.midY))
        }
    }

    private func syncHSTrackerDeck(for offerIDs: [String]) {
        guard offerIDs != recordedSignature else { return }
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/HSTracker/ArenaLastDrafts.json")
        guard let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
              Date().timeIntervalSince(modified) < 15 * 60 else { return }
        guard let data = try? Data(contentsOf: url),
              let drafts = try? ArenaDraft.decodeHistory(data),
              let ids = ArenaDraft.deckBeforeOffer(offerIDs, in: drafts),
              ids.allSatisfy({ cards[$0] != nil }) else { return }
        deck = ids.compactMap { cards[$0] }
        defaults.set(ids, forKey: "liveDeck")
    }

    private func updateDetectedLanguage(isFrench: Bool) {
        frenchAutoDetected = isFrench
        defaults.set(isFrench, forKey: "liveFrenchAutoDetected")
    }

    private func applyDetectedClass(_ name: String) {
        guard !manualClassOverride else { return }
        applyingDetectedClass = true
        selectedClass = name
        applyingDetectedClass = false
        classWasAutoDetected = true
    }
}
