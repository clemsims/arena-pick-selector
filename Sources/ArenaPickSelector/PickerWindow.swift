import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ArenaPickCore

struct PickerWindow: View {
    @ObservedObject var model: PickerModel
    @ObservedObject var overlay: OverlayWindowController
    @State private var isImporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Arena Pick Selector")
                    .font(.largeTitle.bold())
                Text("Enter the three offered cards and rank them from an imported ratings file.")
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Import ratings JSON…") { isImporting = true }
                    .buttonStyle(.borderedProminent)
                Button("Show floating overlay") { overlay.show(model: model) }
                Spacer()
            }

            GroupBox("HSTracker draft history") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("Load saved draft") { model.loadSavedDraft() }
                        Button(model.isFollowing ? "Stop following" : "Follow saved history") {
                            model.toggleFollowing()
                        }
                        Spacer()
                        Button("Previous") { model.moveDraftPick(by: -1) }
                            .disabled(model.draftIndex == 0)
                        Button("Next") { model.moveDraftPick(by: 1) }
                            .disabled(model.draftIndex + 1 >= model.draftPicks.count)
                    }
                    Text(model.draftStatus ?? "Reads the local HSTracker history file. Following requires HSTracker to update it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }

            GroupBox("Ratings source") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.sourceLabel)
                        .font(.callout)
                        .textSelection(.enabled)
                    Text("Imported timestamps describe the file only. Verify its Arena season before relying on scores.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let importError = model.importError {
                        Text(importError).font(.caption).foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }

            GroupBox("Three offered cards") {
                VStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { index in
                        HStack {
                            Text("\(index + 1)").foregroundStyle(.secondary).frame(width: 20)
                            TextField("Card ID or exact card name", text: binding(for: index))
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            GroupBox("Ranked recommendation") {
                VStack(alignment: .leading, spacing: 10) {
                    if model.rankedOffers.isEmpty {
                        Text("No entered card matches the imported ratings.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(model.rankedOffers.enumerated()), id: \.element.id) { rank, offer in
                            HStack(alignment: .firstTextBaseline) {
                                Text("#\(rank + 1)")
                                    .font(.headline.monospacedDigit())
                                    .frame(width: 30, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(offer.rating.name).font(.headline)
                                    Text(offer.rating.cardID)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(offer.rating.score.formatted(.number.precision(.fractionLength(0...2))))
                                    .font(.title3.bold().monospacedDigit())
                            }
                            if rank < model.rankedOffers.count - 1 { Divider() }
                        }
                    }
                    if let firstChoice = model.firstChoice {
                        Label("Top score: \(firstChoice.rating.name)", systemImage: "checkmark.circle.fill")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.top, 2)
                    }
                    if !model.unmatchedOffers.isEmpty {
                        Text("Unrated: \(model.unmatchedOffers.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }

            Spacer(minLength: 0)
            Text("Manual entry or saved history · no game memory access · no pick automation")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(22)
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                let didAccess = url.startAccessingSecurityScopedResource()
                defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                model.importCatalog(data: try Data(contentsOf: url), fileName: url.lastPathComponent)
            } catch {
                model.importError = "Could not open ratings file: \(error.localizedDescription)"
            }
        }
    }

    private func binding(for index: Int) -> Binding<String> {
        Binding(
            get: { model.offers[index] },
            set: { model.offers[index] = $0 }
        )
    }
}

struct OverlayView: View {
    @ObservedObject var model: PickerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Arena picks").font(.headline)
                Spacer()
                Image(systemName: "pin.fill").foregroundStyle(.secondary)
            }
            if model.isPreviewData {
                Text("PREVIEW DATA · EXAMPLE ONLY")
                    .font(.caption2.bold())
                    .foregroundStyle(.orange)
            }
            if model.rankedOffers.isEmpty {
                Text(model.unmatchedOffers.isEmpty ? "Enter three card names in the main window." : "No matching ratings.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(model.rankedOffers.enumerated()), id: \.element.id) { rank, offer in
                    HStack {
                        Text("\(rank + 1)").font(.headline.monospacedDigit()).frame(width: 20)
                        Text(offer.rating.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(offer.rating.score.formatted(.number.precision(.fractionLength(0...2))))
                            .font(.headline.monospacedDigit())
                    }
                    .padding(.vertical, 5)
                    if rank < model.rankedOffers.count - 1 { Divider() }
                }
            }
            if !model.unmatchedOffers.isEmpty {
                Text("Unrated: \(model.unmatchedOffers.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(model.sourceLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(16)
        .frame(minWidth: 320, maxWidth: 400, alignment: .leading)
        .background(.regularMaterial)
    }
}
