import SwiftUI

private let defaultSuggestedStops: [IdelisWebStop] = [
    IdelisWebStop(pole: "Bosquet", name: "Pôle Bosquet"),
    IdelisWebStop(pole: "Gare de Pau", name: "Gare de Pau"),
    IdelisWebStop(pole: "Place Verdun", name: "Place de Verdun"),
    IdelisWebStop(pole: "Université", name: "Université"),
    IdelisWebStop(pole: "Hôpital François Mitterrand", name: "Hôpital François Mitterrand")
]

struct StopPickerSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color { IdelisPalette.surfaceContainerHigh(dark: isDark) }
    private var surfaceColor: Color { IdelisPalette.surfaceContainerLow(dark: isDark) }
    private var textPrimary: Color { IdelisPalette.onSurface(dark: isDark) }
    private var textMuted: Color { IdelisPalette.onSurfaceVariant(dark: isDark) }
    private var outlineColor: Color { IdelisPalette.outline(dark: isDark) }

    private var isSearching: Bool {
        !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var favoriteStops: [GtfsStop] {
        viewModel.allStops.filter { viewModel.favoriteStopIds.contains($0.stopId) }
    }

    private var recentOrSuggestedItems: [StopDisplayItem] {
        var items: [StopDisplayItem] = []
        let allKnown: [GtfsStop] = {
            if viewModel.allStops.contains(where: { $0.stopId == viewModel.selectedStop.stopId }) {
                return viewModel.allStops
            }
            return [viewModel.selectedStop] + viewModel.allStops
        }()

        let ordered = !viewModel.recentStopIds.isEmpty
            ? viewModel.recentStopIds.compactMap { id in allKnown.first(where: { $0.stopId == id }) }
            : ([viewModel.selectedStop] + allKnown)

        for stop in ordered {
            guard !viewModel.favoriteStopIds.contains(stop.stopId) else { continue }
            guard !items.contains(where: { $0.stopId == stop.stopId }) else { continue }
            items.append(StopDisplayItem(stopId: stop.stopId, stopName: stop.stopName, stop: stop, webStop: nil))
            if items.count >= 5 { break }
        }

        if items.count < 5 {
            for suggested in defaultSuggestedStops {
                if items.count >= 5 { break }
                let sid = cleanStopIdForWeb(suggested.pole)
                let exists = viewModel.favoriteStopIds.contains(sid)
                    || items.contains(where: {
                        $0.stopId.caseInsensitiveCompare(sid) == .orderedSame
                            || $0.stopName.caseInsensitiveCompare(suggested.name) == .orderedSame
                    })
                if !exists {
                    items.append(StopDisplayItem(stopId: sid, stopName: suggested.name, stop: nil, webStop: suggested))
                }
            }
        }
        return items
    }

    var body: some View {
        VStack(spacing: 0) {
            // En-tête modal
            HStack(spacing: 8) {
                BusFrontIcon(color: IdelisPalette.primaryGreen)
                    .frame(width: 24, height: 24)
                Text("CHOISIR L'ARRÊT")
                    .font(IdelisFont.title(20, weight: .semibold))
                    .foregroundStyle(textPrimary)
                Spacer()
                Button {
                    viewModel.clearNearestStopError()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(textPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            // Bouton GPS prominent
            Button {
                IdelisHaptics.mediumImpact()
                Task {
                    await viewModel.selectNearestStop()
                    if viewModel.nearestStopErrorMessage == nil {
                        dismiss()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isLocatingNearest {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text("Recherche de l'arrêt le plus proche...")
                            .font(IdelisFont.label(13, weight: .bold))
                    } else {
                        Image(systemName: "location.fill")
                            .font(.system(size: 15, weight: .semibold))
                        Text("SÉLECTIONNER L'ARRÊT LE PLUS PROCHE")
                            .font(IdelisFont.label(13.5, weight: .semibold))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(IdelisPalette.primaryGreen)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLocatingNearest)
            .padding(.horizontal, 20)
            .padding(.top, 10)

            if let err = viewModel.nearestStopErrorMessage, !err.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                    Text(err)
                        .font(IdelisFont.body(11.5, weight: .medium))
                        .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(IdelisPalette.errorContainer(dark: isDark))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }

            // Champ de recherche en direct
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16))
                    .foregroundStyle(textPrimary)
                TextField(
                    "Rechercher un arrêt",
                    text: Binding(
                        get: { viewModel.searchQuery },
                        set: { viewModel.updatePickerSearchQuery($0) }
                    )
                )
                .font(IdelisFont.body(13.5))
                .foregroundStyle(textPrimary)
                .autocorrectionDisabled()

                if viewModel.isWebSearching {
                    ProgressView()
                        .controlSize(.small)
                        .tint(IdelisPalette.primaryGreen)
                }
                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.updatePickerSearchQuery("")
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(textMuted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Effacer")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(surfaceColor)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(outlineColor, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Contenu scrollable
            ScrollView {
                LazyVStack(spacing: 8) {
                    if isSearching {
                        liveSearchResultsSection
                    } else {
                        if !favoriteStops.isEmpty {
                            sectionHeader("MES ARRÊTS FAVORIS", icon: "star.fill", color: Color(hex: "FFB300"))
                            ForEach(favoriteStops) { stop in
                                localStopRow(stop, isFavorite: true)
                            }
                        }

                        sectionHeader("RÉCENTS & SUGGESTIONS", icon: "clock.arrow.circlepath", color: textMuted)
                            .padding(.top, favoriteStops.isEmpty ? 0 : 8)

                        ForEach(recentOrSuggestedItems) { item in
                            if let stop = item.stop {
                                localStopRow(stop, isFavorite: false)
                            } else if let webStop = item.webStop {
                                webStopRow(webStop)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
        }
        .background(bgColor)
    }

    @ViewBuilder
    private var liveSearchResultsSection: some View {
        let trimmed = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if let err = viewModel.webSearchErrorMessage, !viewModel.isWebSearching, trimmed.count >= 2 {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 28))
                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                Text(err)
                    .font(IdelisFont.body(13, weight: .semibold))
                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                    .multilineTextAlignment(.center)
                Button {
                    viewModel.searchWebStops(query: viewModel.searchQuery)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                        Text("Réessayer")
                    }
                    .font(IdelisFont.label(13, weight: .bold))
                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(IdelisPalette.onErrorContainer(dark: isDark).opacity(0.45), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(IdelisPalette.errorContainer(dark: isDark))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 8)
        } else if viewModel.webSuggestions.isEmpty && !viewModel.isWebSearching && trimmed.count >= 2 {
            VStack(spacing: 4) {
                Text("Aucun arrêt trouvé pour \"\(viewModel.searchQuery)\"")
                    .font(IdelisFont.body(13.5, weight: .semibold))
                    .foregroundStyle(textMuted)
                Text("Vérifiez l'orthographe du pôle ou de l'arrêt")
                    .font(IdelisFont.body(11.5))
                    .foregroundStyle(textMuted)
            }
            .padding(.vertical, 28)
        } else {
            ForEach(viewModel.webSuggestions) { webStop in
                webStopRow(webStop)
            }
        }
    }

    private func sectionHeader(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            Text(title)
                .font(IdelisFont.label(11.5, weight: .semibold))
                .foregroundStyle(textMuted)
            Spacer()
        }
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    private func webStopRow(_ webStop: IdelisWebStop) -> some View {
        let webStopId = cleanStopIdForWeb(webStop.pole)
        let isFav = viewModel.favoriteStopIds.contains(webStopId)
        let isSelected = viewModel.selectedStop.stopId == webStopId
            || viewModel.selectedStop.parentStation?.caseInsensitiveCompare(webStop.pole) == .orderedSame

        return HStack(spacing: 10) {
            Button {
                IdelisHaptics.lightImpact()
                viewModel.selectWebStop(webStop)
                dismiss()
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(isSelected ? IdelisPalette.primaryGreen : (isFav ? Color(hex: "FFB300") : IdelisPalette.primaryContainer(dark: isDark)))
                            .frame(width: 34, height: 34)
                        BusFrontIcon(
                            color: (isSelected || isFav) ? .white : IdelisPalette.onSurface(dark: isDark),
                            lineWidthRatio: 2.0 / 24.0
                        )
                        .frame(width: 17, height: 17)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(IdelisDisplayFormatter.formatLocationName(webStop.name))
                            .font(IdelisFont.title(14.5, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(textPrimary)
                            .lineLimit(1)
                        Text("Pôle : \(webStop.pole)")
                            .font(IdelisFont.body(11))
                            .foregroundStyle(textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(IdelisPalette.primaryGreen)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                viewModel.toggleFavoriteWebStop(webStop)
            } label: {
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 18))
                    .foregroundStyle(isFav ? Color(hex: "FFB300") : textMuted)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFav ? "Retirer des favoris" : "Ajouter aux favoris")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .background(
            isSelected
                ? IdelisPalette.primaryContainer(dark: isDark)
                : (isFav ? Color(hex: "FFB300").opacity(0.12) : surfaceColor)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func localStopRow(_ stop: GtfsStop, isFavorite: Bool) -> some View {
        let isSelected = viewModel.selectedStop.stopId == stop.stopId

        return HStack(spacing: 10) {
            Button {
                IdelisHaptics.lightImpact()
                viewModel.selectStop(stop)
                dismiss()
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(isSelected ? IdelisPalette.primaryGreen : (isFavorite ? Color(hex: "FFB300") : IdelisPalette.primaryContainer(dark: isDark)))
                            .frame(width: 34, height: 34)
                        BusFrontIcon(
                            color: (isSelected || isFavorite) ? .white : IdelisPalette.onSurface(dark: isDark),
                            lineWidthRatio: 2.0 / 24.0
                        )
                        .frame(width: 17, height: 17)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(stop.stopName)
                            .font(IdelisFont.title(14.5, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(textPrimary)
                            .lineLimit(1)
                        if let desc = stop.stopDesc, !desc.isEmpty {
                            Text(desc)
                                .font(IdelisFont.body(11))
                                .foregroundStyle(textMuted)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(IdelisPalette.primaryGreen)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                viewModel.toggleFavorite(stopId: stop.stopId)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 18))
                    .foregroundStyle(isFavorite ? Color(hex: "FFB300") : textMuted)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .background(
            isSelected
                ? IdelisPalette.primaryContainer(dark: isDark)
                : (isFavorite ? Color(hex: "FFB300").opacity(0.12) : surfaceColor)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func cleanStopIdForWeb(_ pole: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let cleaned = pole.trimmingCharacters(in: .whitespacesAndNewlines)
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "_" }
        return "WEB_" + String(cleaned)
    }

    private struct StopDisplayItem: Identifiable {
        var id: String { stopId }
        let stopId: String
        let stopName: String
        let stop: GtfsStop?
        let webStop: IdelisWebStop?
    }
}
