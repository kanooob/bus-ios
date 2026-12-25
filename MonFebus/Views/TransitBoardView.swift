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
                        .transition(.opacity)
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

                // 3. Contenu principal avec Pull-to-Refresh
                mainContent
            }
            .background(IdelisPalette.background(dark: isDark))
            .navigationBarHidden(true)
            .sheet(isPresented: $isStopPickerOpen) {
                StopPickerSheet(viewModel: viewModel)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(24)
            }
            .sheet(isPresented: $isTrafficInfoOpen) {
                TrafficInfoSheet(viewModel: viewModel)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(24)
            }
            .sheet(isPresented: $isSettingsOpen) {
                SettingsSheet(viewModel: viewModel)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(24)
            }
            .sheet(item: $viewModel.selectedDepartureForRouteDetail, onDismiss: {
                viewModel.selectedRouteDetail = nil
            }) { _ in
                RouteStopsSheet(viewModel: viewModel)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(24)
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
            // Sélecteur d'arrêt à gauche (>= 48pt de cible tactile)
            Button {
                IdelisHaptics.lightImpact()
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
            .accessibilityLabel("Arrêt sélectionné : \(formattedStop). Appuyer pour changer d'arrêt.")

            // Tuile Info Trafic
            Button {
                IdelisHaptics.lightImpact()
                isTrafficInfoOpen = true
                Task { await viewModel.refreshTrafficAlerts(markReadOnSuccess: true) }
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
            .accessibilityLabel(
                viewModel.unreadTrafficAlertCount > 0
                    ? "Info trafic, \(viewModel.unreadTrafficAlertCount) alerte(s) non lue(s)"
                    : "Info trafic"
            )

            // Tuile Paramètres
            Button {
                IdelisHaptics.lightImpact()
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
            .accessibilityLabel("Paramètres")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Main Content States

    @ViewBuilder
    private var mainContent: some View {
        ScrollView {
            if viewModel.isLoading && viewModel.departures.isEmpty {
                loadingStateView
            } else if viewModel.isStopNotServed && viewModel.departures.isEmpty {
                VStack(spacing: 12) {
                    if let errorMsg = viewModel.departuresErrorMessage {
                        departuresErrorBanner(errorMsg)
                    }
                    stopNotServedCard
                    Text("Glissez de haut en bas pour actualiser ou sélectionnez un autre arrêt")
                        .font(IdelisFont.body(11.5))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            } else if viewModel.departures.isEmpty, let errorMsg = viewModel.departuresErrorMessage {
                errorEmptyStateView(errorMsg)
            } else if viewModel.departures.isEmpty {
                emptyStateView
            } else {
                LazyVStack(spacing: 0) {
                    if viewModel.isTheoreticalFallback {
                        theoreticalFallbackBanner
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                    } else if let errorMsg = viewModel.departuresErrorMessage {
                        departuresErrorBanner(errorMsg)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                    }

                    if viewModel.isStopNotServed {
                        stopNotServedCard
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                    }

                    ForEach(viewModel.filteredDepartures) { departure in
                        DepartureRowView(departure: departure) {
                            IdelisHaptics.lightImpact()
                            viewModel.openRouteDetail(for: departure)
                        }
                    }

                    Spacer(minLength: 24)
                }
                .padding(.top, 4)
            }
        }
        .refreshable {
            await viewModel.refreshDepartures(isManual: true)
        }
    }

    private var loadingStateView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(isDark ? .white : Color(hex: "111111"))
            Text("Chargement des prochains passages...")
                .font(IdelisFont.body(13, weight: .semibold))
                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 120)
    }

    private func errorEmptyStateView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(IdelisPalette.statusDelayed)

            Text("IMPOSSIBLE DE CHARGER LES PASSAGES")
                .font(IdelisFont.title(16, weight: .semibold))
                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                .multilineTextAlignment(.center)

            Text(message)
                .font(IdelisFont.body(13))
                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                .multilineTextAlignment(.center)

            Button {
                IdelisHaptics.mediumImpact()
                Task { await viewModel.refreshDepartures(isManual: true) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                    Text("RÉESSAYER")
                        .font(IdelisFont.label(14, weight: .semibold))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
                .frame(minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(IdelisPalette.primaryGreen)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 88)
        .padding(.horizontal, 24)
    }

    private func departuresErrorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))

                Text("ACTUALISATION IMPOSSIBLE — HORAIRES PRÉCÉDENTS CONSERVÉS")
                    .font(IdelisFont.label(12, weight: .semibold))
                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    viewModel.dismissDeparturesError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer le message d'erreur")
            }

            Text(message)
                .font(IdelisFont.body(11.5))
                .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark).opacity(0.9))

            Button {
                IdelisHaptics.lightImpact()
                Task { await viewModel.refreshDepartures(isManual: true) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                    Text("RÉESSAYER")
                        .font(IdelisFont.label(12.5, weight: .semibold))
                }
                .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(IdelisPalette.onErrorContainer(dark: isDark).opacity(0.45), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
        .background(IdelisPalette.errorContainer(dark: isDark))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var theoreticalFallbackBanner: some View {
        let accent = IdelisPalette.theoreticalAccent(dark: isDark)
        let titleColor = IdelisPalette.theoreticalTitle(dark: isDark)
        let bodyColor = isDark ? Color(hex: "E2E8F0") : Color(hex: "475569")

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                Text("PRÉVISIONS — HORAIRES THÉORIQUES")
                    .font(IdelisFont.label(12.5, weight: .semibold))
                    .foregroundStyle(titleColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text(viewModel.statusMessage.isEmpty
                 ? "Site idelis.fr inaccessible ou trop lent à répondre. Les horaires affichés sont des prévisions théoriques."
                 : viewModel.statusMessage)
                .font(IdelisFont.body(11.5))
                .foregroundStyle(bodyColor)

            Button {
                IdelisHaptics.lightImpact()
                Task { await viewModel.refreshDepartures(isManual: true) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                    Text("RÉESSAYER")
                        .font(IdelisFont.label(12.5, weight: .semibold))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(accent.opacity(0.5), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(12)
        .background(IdelisPalette.theoreticalBg(dark: isDark))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(IdelisPalette.theoreticalBorder(dark: isDark), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var stopNotServedCard: some View {
        let titleColor = IdelisPalette.notServedTitle(dark: isDark)
        let bodyColor = isDark ? Color(hex: "E2E8F0") : Color(hex: "334155")
        let mutedColor = isDark ? Color(hex: "94A3B8") : Color(hex: "64748B")
        let pillBg = IdelisPalette.notServedPillBg(dark: isDark)
        let pillText = IdelisPalette.notServedPillText(dark: isDark)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(titleColor)
                Text("ARRÊT NON DESSERVI")
                    .font(IdelisFont.title(13.5, weight: .semibold))
                    .foregroundStyle(titleColor)
            }

            if !viewModel.notServedEntries.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(viewModel.notServedEntries) { entry in
                        let badgeTextHex = entry.lineRef.uppercased() == "F" ? "121212" : "FFFFFF"
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                LineIconBadge(
                                    lineRef: entry.lineRef,
                                    iconUrl: entry.linePictoUrl,
                                    routeColorHex: entry.lineColorHex,
                                    routeTextColorHex: badgeTextHex,
                                    size: 28
                                )
                                Text(IdelisDisplayFormatter.formatDestinationFull(entry.direction))
                                    .font(IdelisFont.body(13, weight: .medium))
                                    .foregroundStyle(bodyColor)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                            }

                            if !entry.times.isEmpty {
                                WrappingHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                                    ForEach(entry.times, id: \.self) { time in
                                        Text(time)
                                            .font(IdelisFont.label(12, weight: .semibold))
                                            .foregroundStyle(pillText)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(pillBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                }
                                .padding(.leading, 36)
                            }
                        }
                    }
                }
            } else if let msg = viewModel.notServedMessage, !msg.isEmpty {
                Text(msg)
                    .font(IdelisFont.body(12.5))
                    .foregroundStyle(mutedColor)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(IdelisPalette.notServedBg(dark: isDark))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(IdelisPalette.notServedBorder(dark: isDark), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyStateView: some View {
        let subtitle: String = {
            let msg = viewModel.statusMessage
            if !msg.isEmpty
                && !msg.localizedCaseInsensitiveContains("chargement")
                && !msg.localizedCaseInsensitiveContains("aucun prochain passage") {
                return msg
            }
            return "Le site idelis.fr ne signale aucun bus en approche actuellement. Glissez vers le bas pour vérifier."
        }()

        return VStack(spacing: 14) {
            BusFrontIcon(color: IdelisPalette.onSurfaceVariant(dark: isDark).opacity(0.6))
                .frame(width: 48, height: 48)
            Text("AUCUN PROCHAIN PASSAGE POUR CET ARRÊT")
                .font(IdelisFont.title(16, weight: .semibold))
                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(IdelisFont.body(12.5))
                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 88)
        .padding(.horizontal, 24)
    }
}

/// Flow layout simple (équivalent Compose `FlowRow`) pour badges de lignes et pills d'horaires.
struct WrappingHStack: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : currentX, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            view.place(at: CGPoint(x: currentX, y: currentY), proposal: .unspecified)
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
