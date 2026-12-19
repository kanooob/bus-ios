import SwiftUI

struct TransitBoardView: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var isStopPickerOpen = false
    @State private var isTrafficInfoOpen = false
    @State private var isSettingsOpen = false

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 1. Barre supérieure exacte IdelisSketchTopBar
                sketchTopBar

                // Barre de chargement linéaire discrète
                if viewModel.isLoading || viewModel.isDeparturesLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(IdelisPalette.primaryGreen)
                        .frame(height: 3)
                }

                // 2. Bannière Récap annuel en décembre
                if viewModel.isDecemberRecapBannerVisible {
                    DecemberRecapBanner(
                        year: viewModel.currentYear,
                        openingsCount: viewModel.currentYearOpeningsCount,
                        favoriteLine: viewModel.currentYearFavoriteLine,
                        isDarkTheme: isDark,
                        onOpenRecap: { viewModel.openYearlyRecap(viewModel.currentYear) },
                        onDismiss: { viewModel.dismissDecemberRecapBanner() }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // 3. Liste épurée des passages avec Pull-to-Refresh
                departuresList
            }
            .background(IdelisPalette.background(dark: isDark))
            .navigationBarHidden(true)
            .sheet(isPresented: $isStopPickerOpen) {
                StopPickerSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $isTrafficInfoOpen) {
                TrafficInfoSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $isSettingsOpen) {
                SettingsSheet(viewModel: viewModel)
            }
            .sheet(item: $viewModel.selectedDepartureForRouteDetail) { _ in
                RouteStopsSheet(viewModel: viewModel)
            }
            .fullScreenCover(item: $viewModel.activeRecapPresentation) { presentation in
                YearlyRecapStoriesView(presentation: presentation)
            }
        }
    }

    // MARK: - IdelisSketchTopBar

    private var sketchTopBar: some View {
        let formattedStop = IdelisDisplayFormatter.formatLocationName(viewModel.selectedStop.stopName)
        let actionBg = IdelisPalette.surfaceVariant(dark: isDark).opacity(isDark ? 0.55 : 0.72)

        return HStack(spacing: 8) {
            // Sélecteur d'arrêt à gauche
            Button {
                isStopPickerOpen = true
            } label: {
                HStack(spacing: 4) {
                    Text(formattedStop)
                        .font(IdelisFont.title(18, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .frame(minHeight: 48, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Tuile Info Trafic
            Button {
                isTrafficInfoOpen = true
                viewModel.markTrafficAlertsAsRead()
                Task { await viewModel.refreshTrafficAlerts() }
            } label: {
                VStack(spacing: 4) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                            .padding(.horizontal, 6)

                        if viewModel.unreadTrafficAlertCount > 0 {
                            Text(viewModel.unreadTrafficAlertCount > 9 ? "9+" : "\(viewModel.unreadTrafficAlertCount)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(IdelisPalette.primaryGreen)
                                .clipShape(Capsule())
                                .offset(x: 4, y: -4)
                        }
                    }
                    Text("Info")
                        .font(IdelisFont.label(11, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                        .lineLimit(1)
                }
                .frame(minWidth: 68, minHeight: 56)
                .background(actionBg)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            // Tuile Paramètres
            Button {
                viewModel.refreshRecapState()
                isSettingsOpen = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                    Text("Paramètres")
                        .font(IdelisFont.label(11, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                        .lineLimit(1)
                }
                .frame(minWidth: 78, minHeight: 56)
                .background(actionBg)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Departures List

    private var departuresList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let errorMsg = viewModel.departuresErrorMessage {
                    errorBanner(errorMsg)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }

                if viewModel.isTheoreticalFallback {
                    theoreticalFallbackBanner
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }

                if viewModel.isStopNotServed || !viewModel.notServedEntries.isEmpty {
                    notServedCard
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }

                if viewModel.filteredDepartures.isEmpty && !viewModel.isDeparturesLoading && !viewModel.isStopNotServed {
                    emptyStateView
                } else {
                    ForEach(viewModel.filteredDepartures) { departure in
                        DepartureRowView(departure: departure) {
                            viewModel.openRouteDetail(for: departure)
                        }
                    }
                }
            }
        }
        .refreshable {
            await viewModel.refreshDepartures()
        }
    }

    private var theoreticalFallbackBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Horaires théoriques affichés")
                    .font(IdelisFont.title(13.5, weight: .semibold))
                    .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                Text(viewModel.statusMessage)
                    .font(IdelisFont.body(11.5))
                    .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
            }
            Spacer()
            Button("Réessayer") {
                Task { await viewModel.refreshDepartures() }
            }
            .font(IdelisFont.label(12, weight: .bold))
            .foregroundStyle(IdelisPalette.primaryGreen)
        }
        .padding(12)
        .background(Color.orange.opacity(isDark ? 0.16 : 0.12))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.orange.opacity(0.4), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(.orange)
            Text(message)
                .font(IdelisFont.body(12))
                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
            Spacer()
            Button("Réessayer") {
                Task { await viewModel.refreshDepartures() }
            }
            .font(IdelisFont.label(12, weight: .bold))
            .foregroundStyle(IdelisPalette.primaryGreen)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var notServedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .foregroundStyle(.orange)
                Text(viewModel.notServedMessage ?? "Arrêt partiellement non desservi")
                    .font(IdelisFont.title(14, weight: .semibold))
            }
            ForEach(viewModel.notServedEntries) { entry in
                HStack {
                    Text("\(entry.lineName) → \(entry.direction)")
                        .font(IdelisFont.body(12, weight: .medium))
                    Spacer()
                    Text(entry.times.joined(separator: ", "))
                        .font(IdelisFont.body(12))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "bus")
                .font(.system(size: 40))
                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark).opacity(0.6))
            Text("Aucun passage en direct")
                .font(IdelisFont.title(17, weight: .semibold))
                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
            Text("Seuls les bus en temps réel sont affichés. Tirez vers le bas pour actualiser ou changez d'arrêt.")
                .font(IdelisFont.body(13))
                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
        .padding(.horizontal, 24)
    }
}
