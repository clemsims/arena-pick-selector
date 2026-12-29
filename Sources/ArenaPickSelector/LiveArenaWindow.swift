import AppKit
import SwiftUI
import ArenaPickCore

struct LiveArenaWindow: View {
    @ObservedObject var service: LiveArenaService
    @ObservedObject var overlay: OverlayWindowController

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(service.frenchDisplay ? "Arène en direct" : "Live Arena")
                    .font(.largeTitle.bold())
                Spacer(minLength: 8)
                Picker(service.frenchDisplay ? "Langue de l’application" : "App language",
                       selection: $service.languageMode) {
                    Text(service.automaticLanguageLabel).tag(LiveDisplayLanguage.automatic)
                    Text("English").tag(LiveDisplayLanguage.english)
                    Text("Français").tag(LiveDisplayLanguage.french)
                }
                .pickerStyle(.menu)
            }
            Text(service.frenchDisplay
                 ? "Reconnaissance des cartes et scores publics dans Hearthstone."
                 : "Recognize French or English card titles in Hearthstone and compare public tier scores.")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Picker(service.frenchDisplay ? "Classe d’arène" : "Arena class", selection: $service.selectedClass) {
                    ForEach(LiveArenaService.classes, id: \.self) { name in
                        Text(service.localizedClassName(name)).tag(name)
                    }
                }
                Text(service.classSelectionHint).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button(service.scanning
                       ? (service.frenchDisplay ? "Arrêter l’analyse" : "Stop scanning")
                       : (service.frenchDisplay ? "Analyser Hearthstone" : "Start Hearthstone scanning")) {
                    if service.scanning {
                        service.stopScanning()
                    } else {
                        service.startScanning()
                        if service.scanning { overlay.showLive(service: service) }
                    }
                }.buttonStyle(.borderedProminent)
                Button(service.frenchDisplay ? "Afficher le panneau" : "Show live overlay") {
                    overlay.showLive(service: service)
                }
                Button(service.frenchDisplay ? "Actualiser les données" : "Refresh data") {
                    Task { await service.refresh() }
                }
            }
            Text(service.status).font(.callout).textSelection(.enabled)
            if let warning = service.refreshWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(service.frenchDisplay
                 ? "Scores HearthArena actualisés le \(service.sourceDate) · cartes HearthstoneJSON"
                 : "HearthArena tier list fetched \(service.sourceDate) · HearthstoneJSON cards")
                .font(.caption).foregroundStyle(.secondary)
            GroupBox(service.frenchDisplay ? "Offres en direct · correction" : "Live offers · correction") {
                VStack(alignment: .leading, spacing: 10) {
                    Text(service.frenchDisplay
                         ? "Les champs se remplissent au fil du scan. Modifiez une carte et choisissez un résultat pour mettre à jour l’overlay."
                         : "Fields fill as cards are recognized. Edit a card and select a result to update the overlay.")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(0..<3, id: \.self) { index in
                        LiveOfferField(index: index, service: service)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            GroupBox(service.frenchDisplay ? "Comparaison des scores" : "Score comparison") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(service.sortedOffers.enumerated()), id: \.offset) { index, card in
                        LiveCardRow(card: card, service: service, isBest: index == 0)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            GroupBox(service.frenchDisplay
                     ? "Deck d’arène · \(service.deck.count) cartes"
                     : "Drafted deck · \(service.deck.count) cards") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(service.frenchDisplay
                         ? "Courbe de mana et cartes choisies, regroupées par coût."
                         : "Mana curve and picked cards, grouped by cost.")
                        .font(.caption).foregroundStyle(.secondary)
                    DraftDeckViewer(deck: service.deck, service: service)
                    Button(service.frenchDisplay ? "Réinitialiser le deck" : "Reset deck") {
                        service.resetDeck()
                    }.disabled(service.deck.isEmpty)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            Text(service.frenchDisplay
                 ? "Le score détaille le niveau HearthArena, la courbe et les synergies locales. Ces ajustements heuristiques ne sont pas des taux de victoire."
                 : "Each score separates the HearthArena tier, local curve points, and tag synergy points. These heuristics are not win rates.")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(20)
        }
        .task {
            service.startScanning()
            if service.scanning { overlay.showLive(service: service) }
            while !Task.isCancelled {
                await service.refresh()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }
}

struct LiveCardRow: View {
    let card: HearthstoneCard
    @ObservedObject var service: LiveArenaService
    var isBest = false

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                HStack(spacing: 7) {
                    Text(service.displayName(card)).font(.headline)
                    if service.isManualFallback(card) {
                        Label(service.frenchDisplay ? "Saisie" : "Manual", systemImage: "pencil.circle.fill")
                            .font(.caption2.weight(.bold)).foregroundStyle(.teal)
                    }
                    if isBest && service.baseScore(card) != nil {
                        Label(service.frenchDisplay ? "Meilleur" : "Top pick", systemImage: "sparkles")
                            .font(.caption2.weight(.bold)).foregroundStyle(.green)
                    }
                }
                if let base = service.baseScore(card), let adjusted = service.adjustedScore(card) {
                    let parts = service.scoreAdjustment(for: card)
                    Text(service.frenchDisplay ? "Niveau \(Int(base))" : "Tier \(Int(base))")
                        .font(.caption.weight(.semibold))
                    HStack(spacing: 8) {
                        scorePart(service.frenchDisplay ? "Courbe" : "Curve", value: parts.curvePoints)
                        scorePart(service.frenchDisplay ? "Synergie" : "Synergy", value: parts.synergyPoints)
                        Text("= \(adjusted.formatted(.number.precision(.fractionLength(1))))")
                            .fontWeight(.bold)
                    }
                    .font(.caption.monospacedDigit())
                } else {
                    Text(service.frenchDisplay
                         ? "Carte reconnue · aucun score de classe dans les données HearthArena"
                         : "Card recognized · no class tier found in HearthArena data")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            Button(service.frenchDisplay ? "Choisie" : "Picked") { service.markPicked(card) }
                .disabled(service.currentOfferRecorded)
        }
        .padding(8)
        .background(isBest ? Color.green.opacity(0.10) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func scorePart(_ title: String, value: Double) -> some View {
        let tint: Color = value > 0.05 ? .green : (value < -0.05 ? .red : .secondary)
        HStack(spacing: 3) {
            Text(title)
            Image(systemName: value > 0.05 ? "arrow.up" : (value < -0.05 ? "arrow.down" : "arrow.right"))
                .font(.system(size: 9, weight: .heavy))
            Text(String(format: "%+.1f", value))
        }.foregroundStyle(tint)
    }
}

private struct DraftDeckViewer: View {
    let deck: [HearthstoneCard]
    @ObservedObject var service: LiveArenaService

    private var curve: [Int] {
        (0...7).map { bucket in
            deck.filter { min(max($0.cost, 0), 7) == bucket }.count
        }
    }

    private var groups: [(cost: Int, cards: [(card: HearthstoneCard, count: Int)])] {
        let byCost = Dictionary(grouping: deck, by: { min(max($0.cost, 0), 7) })
        return byCost.keys.sorted().map { cost in
            let grouped = Dictionary(grouping: byCost[cost] ?? [], by: \.id)
            let cards = grouped.values.compactMap { copies in
                copies.first.map { (card: $0, count: copies.count) }
            }.sorted { service.displayName($0.card).localizedStandardCompare(service.displayName($1.card)) == .orderedAscending }
            return (cost: cost, cards: cards)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0...7, id: \.self) { cost in
                    VStack(spacing: 3) {
                        Text("\(curve[cost])").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.teal.opacity(curve[cost] == 0 ? 0.18 : 0.82))
                            .frame(height: max(4, CGFloat(curve[cost]) / CGFloat(max(curve.max() ?? 1, 1)) * 34))
                        Text(cost == 7 ? "7+" : "\(cost)").font(.caption2.weight(.semibold))
                    }.frame(maxWidth: .infinity)
                }
            }
            if groups.isEmpty {
                Text(service.frenchDisplay ? "Aucune carte choisie pour l’instant." : "No cards picked yet.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(groups, id: \.cost) { group in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(group.cost == 7 ? "7+" : "\(group.cost)")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(.teal)
                                    .frame(width: 24, alignment: .trailing)
                                Text(group.cards.map { entry in
                                    let name = service.displayName(entry.card)
                                    return entry.count > 1 ? "\(name) ×\(entry.count)" : name
                                }.joined(separator: " · "))
                                    .font(.caption).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }.frame(maxHeight: 116)
            }
        }
    }
}

private struct LiveOfferField: View {
    let index: Int
    @ObservedObject var service: LiveArenaService
    @FocusState private var focused: Bool
    @State private var searching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(index + 1)/3").font(.caption.monospacedDigit().bold())
                if service.offerSlots[index] != nil {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            TextField(service.frenchDisplay ? "Nom français, anglais ou ID" : "French or English name, or ID",
                      text: Binding(get: { service.offerQueries[index] }, set: {
                          searching = true
                          service.editOffer(index, query: $0)
                      }))
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { searching = false; focused = false }
            if focused && searching {
                ForEach(service.cardSuggestions(for: service.offerQueries[index]), id: \.id) { card in
                    Button {
                        service.setOffer(index, card: card)
                        searching = false
                        focused = false
                    } label: {
                        Text(service.displayName(card)).frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                }
            }
        }
        .onChange(of: focused) { _, value in
            if !value { searching = false }
        }
    }
}

struct LiveArenaOverlay: View {
    @ObservedObject var service: LiveArenaService

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    if let card = service.offerSlots[index] {
                        LiveScoreBadge(card: card, service: service)
                            .position(x: [0.208, 0.385, 0.562][index] * geometry.size.width,
                                      y: geometry.size.height * 0.34)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

private struct LiveScoreBadge: View {
    let card: HearthstoneCard
    @ObservedObject var service: LiveArenaService

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(service.displayName(card))
                .font(.system(size: 13, weight: .bold))
                .lineLimit(2)
            if let base = service.baseScore(card), let adjusted = service.adjustedScore(card) {
                let delta = adjusted - base
                let adjustmentColor: Color = delta > 0.05 ? .green : (delta < -0.05 ? .red : .white.opacity(0.75))
                HStack(spacing: 5) {
                    Text("\(Int(base))")
                    Image(systemName: delta > 0.05 ? "arrow.up" : (delta < -0.05 ? "arrow.down" : "arrow.right"))
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(adjustmentColor)
                    Text(String(format: "%+.1f", delta))
                        .foregroundStyle(adjustmentColor)
                    Text("→ \(Int(adjusted.rounded()))")
                        .foregroundStyle(.white.opacity(0.88))
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(width: 180, alignment: .leading)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.32), lineWidth: 1))
    }
}
