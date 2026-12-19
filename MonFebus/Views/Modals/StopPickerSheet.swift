import SwiftUI

struct StopPickerSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var favoriteStops: [GtfsStop] {
        viewModel.allStops.filter { viewModel.favoriteStopIds.contains($0.stopId) }
    }

    private var recentStops: [GtfsStop] {
        viewModel.recentStopIds.compactMap { id in
            viewModel.allStops.first(where: { $0.stopId == id })
        }
    }

    private var filteredLocalStops: [GtfsStop] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return viewModel.allStops }
        return viewModel.allStops.filter {
            $0.stopName.localizedCaseInsensitiveContains(q)
                || ($0.stopDesc?.localizedCaseInsensitiveContains(q) == true)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task {
                            await viewModel.selectNearestStop()
                            if viewModel.nearestStopErrorMessage == nil {
                                dismiss()
                            }
                        }
                    } label: {
                        HStack {
                            if viewModel.isLocatingNearest {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "location.fill")
                                    .foregroundStyle(IdelisPalette.primaryGreen)
                            }
                            Text("Arrêt le plus proche (GPS)")
                                .font(IdelisFont.title(15, weight: .semibold))
                                .foregroundStyle(IdelisPalette.primaryGreen)
                        }
                    }

                    if let err = viewModel.nearestStopErrorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section("Résultats en direct (idelis.fr)") {
                        if viewModel.isWebSearching {
                            HStack {
                                ProgressView().controlSize(.small)
                                Text("Recherche sur idelis.fr...").font(.caption).foregroundStyle(.secondary)
                            }
                        } else if let err = viewModel.webSearchErrorMessage {
                            Text(err).font(.caption).foregroundStyle(.red)
                        } else if viewModel.webSuggestions.isEmpty {
                            Text("Aucun arrêt trouvé sur idelis.fr").font(.caption).foregroundStyle(.secondary)
                        } else {
                            ForEach(viewModel.webSuggestions) { webStop in
                                Button {
                                    viewModel.selectWebStop(webStop)
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(IdelisDisplayFormatter.formatLocationName(webStop.name))
                                                .foregroundStyle(.primary)
                                            Text("Pôle : \(webStop.pole)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right.circle")
                                            .foregroundStyle(IdelisPalette.primaryGreen)
                                    }
                                }
                            }
                        }
                    }
                }

                if !favoriteStops.isEmpty && searchText.isEmpty {
                    Section("Favoris") {
                        ForEach(favoriteStops) { stop in
                            stopRow(stop)
                        }
                    }
                }

                if !recentStops.isEmpty && searchText.isEmpty {
                    Section("Récents") {
                        ForEach(recentStops) { stop in
                            stopRow(stop)
                        }
                    }
                }

                Section("Arrêts enregistrés") {
                    ForEach(filteredLocalStops) { stop in
                        stopRow(stop)
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Rechercher un arrêt Idelis...")
            .onChange(of: searchText) { _, newValue in
                viewModel.searchWebStops(query: newValue)
            }
            .navigationTitle("Choisir un arrêt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func stopRow(_ stop: GtfsStop) -> some View {
        let isFav = viewModel.favoriteStopIds.contains(stop.stopId)
        let isSelected = viewModel.selectedStop.stopId == stop.stopId
        return HStack {
            Button {
                viewModel.selectStop(stop)
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stop.stopName)
                            .font(IdelisFont.title(15.5, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(.primary)
                        if let desc = stop.stopDesc {
                            Text(desc)
                                .font(IdelisFont.body(12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(IdelisPalette.primaryGreen)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                viewModel.toggleFavorite(stopId: stop.stopId)
            } label: {
                Image(systemName: isFav ? "star.fill" : "star")
                    .foregroundStyle(isFav ? .yellow : .gray)
            }
            .buttonStyle(.plain)
            .padding(.leading, 8)
        }
    }
}
