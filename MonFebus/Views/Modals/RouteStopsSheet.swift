import SwiftUI

struct RouteStopsSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchQuery = ""
    @State private var isSearchExpanded = false

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color { IdelisPalette.background(dark: isDark) }
    private var textPrimary: Color { isDark ? Color(hex: "F8FAFC") : Color(hex: "0F172A") }
    private var textSecondary: Color { isDark ? Color(hex: "94A3B8") : Color(hex: "475569") }
    private var dividerColor: Color { isDark ? Color(hex: "263244") : Color(hex: "E2E8F0") }
    private var pillBg: Color { isDark ? Color(hex: "1E293B") : .white }
    private var cardSurface: Color { isDark ? Color(hex: "172030") : Color(hex: "F6F8FB") }

    var body: some View {
        Group {
            if let detail = viewModel.selectedRouteDetail {
                routeContent(detail)
            } else {
                ZStack {
                    bgColor.ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(IdelisPalette.primaryGreen)
                        Text("Chargement de tous les arrêts de la ligne...")
                            .font(IdelisFont.body(13.5, weight: .medium))
                            .foregroundStyle(textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)

                    VStack {
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 16, weight: .semibold))
                                    Text("Retour")
                                        .font(IdelisFont.label(14, weight: .semibold))
                                }
                                .foregroundStyle(textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.top, 8)
                        Spacer()
                    }
                }
            }
        }
        .background(bgColor)
    }

    private func routeContent(_ detail: RouteLineDetail) -> some View {
        let routeColor = Color(hex: detail.colorHex, default: IdelisPalette.idelisGold)
        let filteredStops = filterStops(detail.stops, query: searchQuery)

        return VStack(spacing: 0) {
            // 1. En-tête teinté aux couleurs de la ligne
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        IdelisHaptics.lightImpact()
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(textPrimary)
                            .frame(width: 38, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retour")

                    LineIconBadge(
                        lineRef: detail.lineCode,
                        iconUrl: detail.iconUrl,
                        routeColorHex: detail.colorHex,
                        routeTextColorHex: detail.textColorHex,
                        size: 40
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(detail.lineLabel)
                                .font(IdelisFont.title(16, weight: .semibold))
                                .foregroundStyle(textPrimary)
                                .lineLimit(1)

                            if let quai = detail.quaiLabel, !quai.isEmpty {
                                Text(quai)
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(textPrimary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(routeColor.opacity(isDark ? 0.24 : 0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }

                        if let vehicleRef = detail.vehicleRef, !vehicleRef.isEmpty {
                            Text("Véhicule \(vehicleRef)")
                                .font(IdelisFont.body(11, weight: .medium))
                                .foregroundStyle(textSecondary)
                                .lineLimit(1)
                        } else if !detail.routeLongName.isEmpty && detail.routeLongName.caseInsensitiveCompare(detail.lineLabel) != .orderedSame {
                            Text(detail.routeLongName)
                                .font(IdelisFont.body(11.5, weight: .medium))
                                .foregroundStyle(textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if !detail.stops.isEmpty {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if isSearchExpanded {
                                    isSearchExpanded = false
                                    searchQuery = ""
                                } else {
                                    isSearchExpanded = true
                                }
                            }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(isSearchExpanded || !searchQuery.isEmpty ? routeColor : textPrimary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isSearchExpanded ? "Masquer la recherche" : "Rechercher un arrêt")
                    }

                    Button {
                        IdelisHaptics.lightImpact()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(textPrimary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Fermer")
                }

                // Bloc Direction
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Direction :")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(textSecondary)
                        Spacer()
                        Text(detail.totalStopsCount > 0 ? "\(detail.totalStopsCount) arrêts" : (detail.isLoadingStops ? "Chargement..." : "0 arrêt"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(textPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(isDark ? Color(hex: "1F2B3D") : Color(hex: "E9EFF6"))
                            .clipShape(Capsule())
                    }

                    Text(detail.terminusName.uppercased())
                        .font(IdelisFont.title(20, weight: .semibold))
                        .foregroundStyle(textPrimary)
                        .lineLimit(2)

                    if !detail.startName.isEmpty {
                        Text("Depuis \(detail.startName)")
                            .font(IdelisFont.body(11.5, weight: .medium))
                            .foregroundStyle(textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(.top, 10)
                .padding(.trailing, 8)

                // Bandeau temps réel compact
                if detail.waitMinutes != nil || detail.expectedTimeFormatted != nil || detail.aimedTimeFormatted != nil || detail.stopsRemainingToTerminus != nil {
                    realtimeStatusCard(detail, routeColor: routeColor)
                        .padding(.top, 10)
                        .padding(.trailing, 8)
                }

                // Sélecteur de direction
                if detail.availableDirections.count > 1 {
                    Picker("Direction", selection: Binding(
                        get: { detail.selectedDirection },
                        set: { newDir in
                            IdelisHaptics.selection()
                            searchQuery = ""
                            isSearchExpanded = false
                            viewModel.switchRouteDirection(newDir)
                        }
                    )) {
                        ForEach(detail.availableDirections, id: \.self) { dir in
                            Text(dir).tag(dir)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.top, 10)
                    .padding(.trailing, 8)
                }

                // Barre de recherche dépliable
                if isSearchExpanded || !searchQuery.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15))
                            .foregroundStyle(textSecondary)
                        TextField("Filtrer les \(detail.totalStopsCount) arrêts...", text: $searchQuery)
                            .font(IdelisFont.body(13.5))
                            .foregroundStyle(textPrimary)
                            .autocorrectionDisabled()
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(routeColor.opacity(0.65), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 10)
                    .padding(.trailing, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(
                LinearGradient(
                    colors: [
                        routeColor.opacity(isDark ? 0.24 : 0.14),
                        routeColor.opacity(isDark ? 0.06 : 0.02),
                        bgColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Rectangle()
                .fill(dividerColor)
                .frame(height: 1)

            // 2. Liste des arrêts avec tracé vertical continu
            if detail.stops.isEmpty && detail.isLoadingStops {
                VStack(spacing: 12) {
                    ProgressView().tint(routeColor)
                    Text("Chargement de tous les arrêts de la ligne...")
                        .font(IdelisFont.body(13.5, weight: .medium))
                        .foregroundStyle(textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if detail.stops.isEmpty, let err = detail.errorMessage, !err.isEmpty {
                VStack(spacing: 12) {
                    Text(err)
                        .font(IdelisFont.body(13.5, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                        .multilineTextAlignment(.center)
                    Button("Réessayer") {
                        if let dep = viewModel.selectedDepartureForRouteDetail {
                            viewModel.openRouteDetail(for: dep)
                        }
                    }
                    .font(IdelisFont.label(14, weight: .bold))
                    .foregroundStyle(routeColor)
                }
                .padding(18)
                .background(IdelisPalette.errorContainer(dark: isDark))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if detail.stops.isEmpty {
                ContentUnavailableView(
                    "Itinéraire indisponible",
                    systemImage: "map",
                    description: Text("Aucun arrêt détaillé disponible pour cette ligne pour le moment.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredStops.isEmpty {
                Text("Aucun arrêt ne correspond à \"\(searchQuery)\"")
                    .font(IdelisFont.body(13.5))
                    .foregroundStyle(textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(filteredStops.enumerated()), id: \.element.id) { index, stopItem in
                                timelineRow(
                                    item: stopItem,
                                    routeColor: routeColor,
                                    isTerminusAtTop: detail.isTerminusAtTop,
                                    isFirst: index == 0,
                                    isLast: index == filteredStops.count - 1
                                )
                                .id(stopItem.id)
                            }
                            Spacer(minLength: 40)
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                    }
                    .onAppear {
                        if searchQuery.isEmpty,
                           let currentIdx = filteredStops.firstIndex(where: { $0.isCurrentStop }),
                           currentIdx > 1 {
                            let targetId = filteredStops[max(0, currentIdx - 1)].id
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    proxy.scrollTo(targetId, anchor: .top)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func realtimeStatusCard(_ detail: RouteLineDetail, routeColor: Color) -> some View {
        let waitMins = detail.waitMinutes
        let waitLabel: String? = waitMins.map { mins in
            if mins <= 0 { return "Imminent" }
            if mins == 1 { return "Dans 1 min" }
            return "Dans \(mins) min"
        }
        let isImminent = (waitMins ?? 99) <= 1
        let arrivalClock = detail.expectedTimeFormatted.flatMap { $0.contains(":") ? $0 : nil }
            ?? detail.aimedTimeFormatted.flatMap { $0.contains(":") ? $0 : nil }

        // Ne jamais afficher rawDelayMinutes brut lorsqu'il est indéterminé
        let statusText: String = {
            if !detail.isRealTime { return "Prévision théorique" }
            if detail.isDelayIndeterminate { return "Écart inconnu" }
            if detail.delayMinutes > 0 { return "+\(detail.delayMinutes) min" }
            if detail.delayMinutes < 0 { return "\(detail.delayMinutes) min" }
            return "À l'heure"
        }()
        let statusColor: Color = {
            if !detail.isRealTime || detail.isDelayIndeterminate { return textSecondary }
            if detail.delayMinutes > 0 { return isDark ? IdelisPalette.statusDelayedDark : IdelisPalette.statusDelayed }
            if detail.delayMinutes < 0 { return isDark ? IdelisPalette.statusEarlyDark : IdelisPalette.statusEarly }
            return isDark ? IdelisPalette.statusGreenDark : IdelisPalette.statusGreen
        }()

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let waitLabel {
                        Image(systemName: "clock")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isImminent ? IdelisPalette.statusDelayed : routeColor)
                        Text(waitLabel)
                            .font(IdelisFont.title(14.5, weight: .bold))
                            .foregroundStyle(isImminent ? IdelisPalette.statusDelayed : textPrimary)
                    }
                    if let remaining = detail.stopsRemainingToTerminus {
                        if waitLabel != nil {
                            Text("•")
                                .font(.system(size: 12))
                                .foregroundStyle(textSecondary)
                        }
                        Text(remaining == 0 ? "Terminus atteint" : (remaining == 1 ? "1 arrêt restant" : "\(remaining) arrêts restants"))
                            .font(IdelisFont.body(12, weight: .semibold))
                            .foregroundStyle(textSecondary)
                            .lineLimit(1)
                    }
                }
                Text("À \(IdelisDisplayFormatter.formatLocationName(viewModel.selectedStop.stopName))")
                    .font(IdelisFont.body(11.5, weight: .medium))
                    .foregroundStyle(textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if arrivalClock != nil || detail.isDelayIndeterminate {
                VStack(alignment: .trailing, spacing: 3) {
                    if let arrivalClock {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(textSecondary)
                            Text(arrivalClock)
                                .font(IdelisFont.title(13.5, weight: .bold))
                                .foregroundStyle(textPrimary)
                        }
                    }
                    Text(statusText)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(statusColor.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(pillBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(dividerColor, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func timelineRow(
        item: RouteStopItem,
        routeColor: Color,
        isTerminusAtTop: Bool,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let trackUpcoming = routeColor.opacity(0.90)
        let trackPassed = isDark ? Color(hex: "334155") : Color(hex: "CBD5E1")
        let isTopPassed = isTerminusAtTop ? item.isPassedBeforeCurrent : (item.isPassedBeforeCurrent || item.isCurrentStop)
        let isBottomPassed = isTerminusAtTop ? (item.isPassedBeforeCurrent || item.isCurrentStop) : item.isPassedBeforeCurrent
        let isKeyStop = item.isCurrentStop || item.isTerminus || item.isStart
        let startBlue = Color(hex: "1976D2")

        let rowBg: Color = {
            if item.isCurrentStop { return routeColor.opacity(isDark ? 0.18 : 0.11) }
            if item.isTerminus { return routeColor.opacity(isDark ? 0.12 : 0.06) }
            if item.isStart { return startBlue.opacity(isDark ? 0.16 : 0.08) }
            return .clear
        }()

        let rowBorder: Color? = {
            if item.isCurrentStop { return routeColor.opacity(0.70) }
            if item.isTerminus { return routeColor.opacity(0.35) }
            if item.isStart { return startBlue.opacity(0.42) }
            return nil
        }()

        return Button {
            viewModel.selectStopFromRouteDetail(item.stopName)
            dismiss()
        } label: {
            HStack(spacing: 6) {
                // Pastille centrée sur l'axe vertical (x = 22)
                ZStack {
                    if item.isCurrentStop {
                        Circle()
                            .fill(routeColor.opacity(0.25))
                            .frame(width: 28, height: 28)
                        Circle()
                            .fill(routeColor)
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 7, height: 7)
                    } else if item.isTerminus {
                        Circle()
                            .fill(routeColor)
                            .frame(width: 22, height: 22)
                            .overlay(Circle().stroke(bgColor, lineWidth: 2.5))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 8, height: 8)
                    } else if item.isStart {
                        Circle()
                            .fill(startBlue)
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(bgColor, lineWidth: 2))
                        Image(systemName: "bus.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                    } else {
                        Circle()
                            .fill(bgColor)
                            .frame(width: 12, height: 12)
                            .overlay(
                                Circle()
                                    .stroke(item.isPassedBeforeCurrent ? trackPassed : routeColor, lineWidth: 2.5)
                            )
                    }
                }
                .frame(width: 44)

                VStack(alignment: .leading, spacing: 3) {
                    if item.isTerminus || item.isStart || item.isCurrentStop {
                        HStack(spacing: 6) {
                            if item.isTerminus {
                                badgePill("TERMINUS", bg: routeColor.opacity(0.16), fg: isDark ? .white : textPrimary)
                            } else if item.isStart {
                                badgePill("DÉPART DE LA LIGNE", bg: startBlue.opacity(0.18), fg: isDark ? Color(hex: "93C5FD") : Color(hex: "1565C0"))
                            }
                            if item.isCurrentStop {
                                badgePill("VOTRE ARRÊT", bg: routeColor, fg: .white)
                            }
                        }
                    }

                    Text(item.stopName)
                        .font(IdelisFont.title(isKeyStop ? 15.5 : 14.5, weight: isKeyStop ? .semibold : .medium))
                        .foregroundStyle(textPrimary)
                        .opacity(item.isPassedBeforeCurrent && !isKeyStop ? 0.78 : 1.0)
                        .lineLimit(1)

                    if let commune = item.commune, !commune.isEmpty {
                        Text(commune)
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, isKeyStop ? 10 : 9)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(textSecondary.opacity(0.5))
                    .padding(.trailing, 10)
            }
            .frame(minHeight: 54)
            .background(
                ZStack {
                    if rowBg != .clear {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(rowBg)
                            .padding(.vertical, isKeyStop ? 3 : 0)
                    }
                    if let rowBorder {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(rowBorder, lineWidth: 1)
                            .padding(.vertical, isKeyStop ? 3 : 0)
                    }
                }
            )
            .background(alignment: .leading) {
                GeometryReader { geo in
                    let x: CGFloat = 22
                    let midY = geo.size.height / 2
                    if !isFirst {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x, y: midY))
                        }
                        .stroke(isTopPassed ? trackPassed : trackUpcoming, lineWidth: 4)
                    }
                    if !isLast {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: midY))
                            p.addLine(to: CGPoint(x: x, y: geo.size.height))
                        }
                        .stroke(isBottomPassed ? trackPassed : trackUpcoming, lineWidth: 4)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func badgePill(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private func filterStops(_ stops: [RouteStopItem], query: String) -> [RouteStopItem] {
        let q = normalizeQuery(query)
        guard !q.isEmpty else { return stops }
        return stops.filter {
            normalizeQuery($0.stopName).contains(q) || normalizeQuery($0.canonicalName).contains(q)
        }
    }

    private func normalizeQuery(_ raw: String) -> String {
        raw.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
