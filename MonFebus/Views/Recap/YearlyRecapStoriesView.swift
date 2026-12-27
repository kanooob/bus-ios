import SwiftUI

enum RecapSlideType: Int, CaseIterable {
    case openingsAndTimeSlot
    case topStops
    case favoriteLine
    case cumulativeDelay
    case yearComparison
    case finalSummaryCard
}

struct YearlyRecapStoriesView: View {
    let presentation: YearlyRecapPresentation
    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex: Int = 0
    @State private var navigationDirection: Int = 1
    @State private var progress: Double = 0
    @State private var isHolding: Bool = false
    @State private var timerTask: Task<Void, Never>?
    @State private var renderedShareImage: Image?
    @State private var renderedUiImage: UIImage?

    private var snapshot: YearlyRecapSnapshot { presentation.snapshot }
    private var comparison: YearComparisonSummary? { presentation.comparison }

    private var slides: [RecapSlideType] {
        var list: [RecapSlideType] = [
            .openingsAndTimeSlot,
            .topStops,
            .favoriteLine,
            .cumulativeDelay
        ]
        if comparison != nil { list.append(.yearComparison) }
        list.append(.finalSummaryCard)
        return list
    }

    private var activeSlide: RecapSlideType {
        slides[min(max(currentIndex, 0), slides.count - 1)]
    }

    private var favoriteLineColor: Color {
        guard let hex = snapshot.favoriteLine?.colorHex else { return IdelisPalette.idelisGold }
        return Color(hex: hex, default: IdelisPalette.idelisGold)
    }

    private var favoriteLineTextColor: Color {
        guard let hex = snapshot.favoriteLine?.textColorHex else { return .white }
        return Color(hex: hex, default: .white)
    }

    private var primaryAccent: Color {
        switch activeSlide {
        case .openingsAndTimeSlot: return IdelisPalette.idelisT1Blue
        case .topStops: return IdelisPalette.idelisT3Green
        case .favoriteLine: return favoriteLineColor
        case .cumulativeDelay:
            if snapshot.cumulativeDelayMinutes > 0 { return IdelisPalette.idelisT2Orange }
            if snapshot.cumulativeDelayMinutes < 0 { return IdelisPalette.idelisL5Cyan }
            return IdelisPalette.idelisT3Green
        case .yearComparison: return IdelisPalette.idelisT4Purple
        case .finalSummaryCard: return favoriteLineColor
        }
    }

    private var secondaryAccent: Color {
        switch activeSlide {
        case .openingsAndTimeSlot: return IdelisPalette.idelisL5Cyan
        case .topStops: return IdelisPalette.idelisGold
        case .favoriteLine: return IdelisPalette.idelisT1Blue
        case .cumulativeDelay: return IdelisPalette.idelisT4Purple
        case .yearComparison: return IdelisPalette.idelisT1Blue
        case .finalSummaryCard: return IdelisPalette.idelisT1Blue
        }
    }

    var body: some View {
        ZStack {
            // 1. Fond profond + 2 halos radiaux + courbe graphique façon réseau de bus (identique à Android)
            wrappedBackground
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.48), value: activeSlide)

            // 2. Contenu principal
            VStack(spacing: 0) {
                // Barres de progression
                progressBars
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                // En-tête Wrapped
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(primaryAccent.opacity(0.28))
                            .frame(width: 28, height: 28)
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("MON FÉBUS WRAPPED • \(String(snapshot.year))")
                            .font(.system(size: 11.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(.white)
                        Text(presentation.isCurrentYear ? "Année en cours (données incomplètes)" : "Récapitulatif archivé")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()

                    Button {
                        IdelisHaptics.lightImpact()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Fermer le récap")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // Zone slide active
                ZStack {
                    slideContent
                        .id(activeSlide)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: navigationDirection >= 0 ? .trailing : .leading)),
                            removal: .opacity.combined(with: .move(edge: navigationDirection >= 0 ? .leading : .trailing))
                        ))
                }
                .frame(maxWidth: 620, maxHeight: .infinity)
                .padding(.horizontal, 20)

                // Pied de navigation discret (identique à Android)
                HStack {
                    Text(currentIndex > 0 ? "‹ Tap gauche : précédent" : " ")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Text("\(currentIndex + 1) / \(slides.count)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(currentIndex < slides.count - 1 ? "Tap droite : suivant ›" : " ")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }

            // Zones de tap (gauche 35% = précédent, droite 65% = suivant) + appui long pause
            if activeSlide != .finalSummaryCard {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        Color.clear
                            .frame(width: geo.size.width * 0.35)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                IdelisHaptics.selection()
                                goPrevious()
                            }
                            .onLongPressGesture(minimumDuration: 0.2, pressing: { pressing in
                                isHolding = pressing
                            }, perform: {})

                        Color.clear
                            .frame(width: geo.size.width * 0.65)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                IdelisHaptics.selection()
                                goNext()
                            }
                            .onLongPressGesture(minimumDuration: 0.2, pressing: { pressing in
                                isHolding = pressing
                            }, perform: {})
                    }
                }
                .padding(.top, 76)
                .padding(.bottom, 42)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            startTimer()
            renderShareCard()
        }
        .onDisappear { timerTask?.cancel() }
        .onChange(of: currentIndex) { _, _ in
            progress = 0
            startTimer()
        }
        .gesture(
            DragGesture(minimumDistance: 35)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if dy > 110 && abs(dy) > abs(dx) {
                        dismiss()
                    } else if dx < -55 {
                        goNext()
                    } else if dx > 55 {
                        goPrevious()
                    }
                }
        )
    }

    // MARK: - Wrapped Background

    private var wrappedBackground: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxDim = max(w, h)

            ZStack {
                LinearGradient(
                    colors: [Color(hex: "0A0E17"), Color(hex: "0F172A"), Color(hex: "080B12")],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [primaryAccent.opacity(0.34), .clear],
                    center: UnitPoint(x: 0.85, y: 0.16),
                    startRadius: 10,
                    endRadius: maxDim * 0.55
                )

                RadialGradient(
                    colors: [secondaryAccent.opacity(0.22), .clear],
                    center: UnitPoint(x: 0.12, y: 0.82),
                    startRadius: 10,
                    endRadius: maxDim * 0.50
                )

                // Courbe graphique façon tracé de réseau de bus
                Path { path in
                    path.move(to: CGPoint(x: -40, y: h * 0.78))
                    path.addCurve(
                        to: CGPoint(x: w + 40, y: h * 0.75),
                        control1: CGPoint(x: w * 0.28, y: h * 0.70),
                        control2: CGPoint(x: w * 0.68, y: h * 0.90)
                    )
                }
                .stroke(primaryAccent.opacity(0.20), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
    }

    // MARK: - Progress & Navigation

    private var progressBars: some View {
        HStack(spacing: 5) {
            ForEach(0..<slides.count, id: \.self) { idx in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.26))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: barWidth(for: idx, totalWidth: geo.size.width))
                    }
                }
                .frame(height: 3.5)
            }
        }
    }

    private func barWidth(for index: Int, totalWidth: CGFloat) -> CGFloat {
        if index < currentIndex { return totalWidth }
        if index > currentIndex { return 0 }
        return totalWidth * CGFloat(min(max(progress, 0), 1))
    }

    private func goNext() {
        guard currentIndex < slides.count - 1 else { return }
        // Poser la direction HORS transaction d'animation avant de changer l'index
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            navigationDirection = 1
        }
        withAnimation(.easeInOut(duration: 0.26)) {
            currentIndex += 1
        }
    }

    private func goPrevious() {
        guard currentIndex > 0 else {
            progress = 0
            return
        }
        // Poser la direction HORS transaction d'animation avant de changer l'index
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            navigationDirection = -1
        }
        withAnimation(.easeInOut(duration: 0.26)) {
            currentIndex -= 1
        }
    }

    private func startTimer() {
        timerTask?.cancel()
        if activeSlide == .finalSummaryCard {
            progress = 1
            return
        }
        timerTask = Task {
            let step = 0.015
            while !Task.isCancelled && activeSlide != .finalSummaryCard {
                try? await Task.sleep(nanoseconds: 97_000_000)
                guard !isHolding else { continue }
                await MainActor.run {
                    progress += step
                    if progress >= 1.0 {
                        progress = 0
                        goNext()
                    }
                }
            }
        }
    }

    // MARK: - Slides

    @ViewBuilder
    private var slideContent: some View {
        switch activeSlide {
        case .openingsAndTimeSlot:
            openingsSlide
        case .topStops:
            topStopsSlide
        case .favoriteLine:
            favoriteLineSlide
        case .cumulativeDelay:
            delaySlide
        case .yearComparison:
            if let comp = comparison {
                comparisonSlide(comp)
            }
        case .finalSummaryCard:
            finalSummarySlide
        }
    }

    // Slide 1: Ouvertures & créneau horaire favori
    private var openingsSlide: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    storyPillBadge("VOTRE RYTHME \(String(snapshot.year))", accent: primaryAccent)

                    Text("\(snapshot.totalOpenings)")
                        .font(IdelisFont.title(72, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 8)

                    Text(snapshot.totalOpenings <= 1 ? "ouverture de Mon Fébus" : "ouvertures de Mon Fébus")
                        .font(IdelisFont.title(20, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .multilineTextAlignment(.center)
                }

                storyGlassCard(accent: primaryAccent) {
                    VStack(spacing: 16) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(primaryAccent.opacity(0.25))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "clock")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CRÉNEAU HORAIRE FAVORI")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(primaryAccent.opacity(0.95))
                                Text(snapshot.favoriteTimeSlot.label)
                                    .font(IdelisFont.title(16, weight: .bold))
                                    .foregroundStyle(.white)
                                if let peakDay = snapshot.favoriteTimeSlot.peakDayLabel {
                                    Text("Jour le plus actif : \(peakDay)")
                                        .font(IdelisFont.body(12))
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                            }
                            Spacer()
                        }

                        hourlyChartWithAxis
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }

    private var hourlyChartWithAxis: some View {
        let maxVal = max(1, snapshot.hourlyDistribution.max() ?? 1)
        return VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<24, id: \.self) { hour in
                    let val = hour < snapshot.hourlyDistribution.count ? snapshot.hourlyDistribution[hour] : 0
                    let ratio = val > 0 ? max(0.14, CGFloat(val) / CGFloat(maxVal)) : 0.08
                    let isPeak = hour == snapshot.favoriteTimeSlot.peakHour && val > 0
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(isPeak ? primaryAccent : (val > 0 ? Color.white.opacity(0.55) : Color.white.opacity(0.14)))
                        .frame(height: 64 * ratio)
                }
            }
            .frame(height: 64)

            HStack {
                ForEach(["00h", "06h", "12h", "18h", "23h"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    if label != "23h" { Spacer() }
                }
            }
        }
    }

    // Slide 2: Top 3 des arrêts
    private var topStopsSlide: some View {
        let firstStop = snapshot.topStops.first
        let maxCount = max(1, snapshot.topStops.map(\.count).max() ?? 1)
        let podiumColors: [Color] = [IdelisPalette.idelisGold, IdelisPalette.idelisL5Cyan, IdelisPalette.idelisT2Orange]

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                VStack(spacing: 12) {
                    storyPillBadge("VOTRE ARRÊT NUMÉRO 1", accent: primaryAccent)

                    ZStack {
                        Circle()
                            .fill(IdelisPalette.idelisGold.opacity(0.22))
                            .frame(width: 56, height: 56)
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(IdelisPalette.idelisGold)
                    }

                    Text(firstStop?.stopName ?? "Aucun arrêt consulté")
                        .font(IdelisFont.title(28, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text(firstStop != nil
                         ? "\(firstStop!.count) consultation\(firstStop!.count > 1 ? "s" : "") cette année"
                         : "Sélectionnez un arrêt pour commencer le suivi")
                        .font(IdelisFont.body(13.5))
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                }

                storyGlassCard(accent: primaryAccent) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("TOP 3 DES ARRÊTS")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(primaryAccent.opacity(0.95))

                        if snapshot.topStops.isEmpty {
                            Text("Aucun arrêt enregistré pour cette année.")
                                .font(IdelisFont.body(13))
                                .foregroundStyle(.white.opacity(0.75))
                        } else {
                            ForEach(Array(snapshot.topStops.prefix(3).enumerated()), id: \.element.id) { idx, stop in
                                let barColor = idx < podiumColors.count ? podiumColors[idx] : primaryAccent
                                let ratio = max(0.15, CGFloat(stop.count) / CGFloat(maxCount))
                                VStack(spacing: 6) {
                                    HStack {
                                        Text("#\(idx + 1)")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(barColor)
                                            .frame(width: 28, height: 28)
                                            .background(barColor.opacity(0.24))
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                        Text(stop.stopName)
                                            .font(IdelisFont.title(14.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)

                                        Spacer()

                                        Text("\(stop.count)×")
                                            .font(IdelisFont.label(14, weight: .bold))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.12))
                                            Capsule()
                                                .fill(barColor)
                                                .frame(width: geo.size.width * ratio)
                                        }
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }

    // Slide 3: Ligne favorite + autres lignes
    private var favoriteLineSlide: some View {
        let secondaryLines = Array(snapshot.topLines.dropFirst())
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                storyPillBadge("VOTRE LIGNE FAVORITE", accent: favoriteLineColor)

                VStack(spacing: 14) {
                    if let fav = snapshot.favoriteLine {
                        LineIconBadge(
                            lineRef: fav.lineRef,
                            iconUrl: fav.iconUrl,
                            routeColorHex: fav.colorHex,
                            routeTextColorHex: fav.textColorHex,
                            size: 96
                        )
                        Text(fav.lineName)
                            .font(IdelisFont.title(30, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Text("\(fav.count) passage\(fav.count > 1 ? "s" : "") suivi\(fav.count > 1 ? "s" : "") cette année")
                            .font(IdelisFont.body(14.5))
                            .foregroundStyle(.white.opacity(0.86))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(favoriteLineColor.opacity(0.35))
                                .frame(width: 84, height: 84)
                            Image(systemName: "bus.fill")
                                .font(.system(size: 38))
                                .foregroundStyle(.white)
                        }
                        Text("Aucune ligne enregistrée")
                            .font(IdelisFont.title(20, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Consultez les prochains bus à votre arrêt pour découvrir votre ligne n° 1.")
                            .font(IdelisFont.body(13))
                            .foregroundStyle(.white.opacity(0.78))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
                .background(favoriteLineColor.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(favoriteLineColor.opacity(0.65), lineWidth: 1.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                if !secondaryLines.isEmpty {
                    storyGlassCard(accent: favoriteLineColor) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("AUTRES LIGNES FRÉQUENTÉES")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(favoriteLineColor.opacity(0.95))

                            ForEach(Array(secondaryLines.enumerated()), id: \.element.id) { idx, line in
                                HStack(spacing: 10) {
                                    Text("#\(idx + 2)")
                                        .font(IdelisFont.label(13, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.7))
                                        .frame(width: 28, alignment: .leading)
                                    LineIconBadge(
                                        lineRef: line.lineRef,
                                        iconUrl: line.iconUrl,
                                        routeColorHex: line.colorHex,
                                        routeTextColorHex: line.textColorHex,
                                        size: 34
                                    )
                                    Text(line.lineName)
                                        .font(IdelisFont.body(15, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(line.count)×")
                                        .font(IdelisFont.label(14, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }

    // Slide 4: Retard cumulé + 4 stats (dont "En avance")
    private var delaySlide: some View {
        let total = snapshot.cumulativeDelayMinutes
        let formattedValue = total > 0 ? "+\(total) min" : "\(total) min"
        let comment: String = {
            if snapshot.delayObservationsCount == 0 {
                return "Aucun passage temps réel observé pour le moment."
            }
            if total > 0 {
                return "Au total, vos bus ont cumulé \(formattedValue) de retard net."
            }
            if total < 0 {
                return "Bonne surprise : vos bus ont cumulé \(abs(total)) min d'avance nette !"
            }
            return "Équilibre parfait : les retards et avances se sont exactement compensés."
        }()

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    storyPillBadge("RETARD CUMULÉ \(String(snapshot.year))", accent: primaryAccent)

                    ZStack {
                        Circle()
                            .fill(primaryAccent.opacity(0.24))
                            .frame(width: 56, height: 56)
                        Image(systemName: "clock")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    Text(formattedValue)
                        .font(IdelisFont.title(58, weight: .bold))
                        .foregroundStyle(.white)

                    Text(comment)
                        .font(IdelisFont.body(14.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .multilineTextAlignment(.center)
                }

                storyGlassCard(accent: primaryAccent) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("DÉTAIL DES OBSERVATIONS TEMPS RÉEL")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(primaryAccent.opacity(0.95))
                            Text("Chaque minute de retard s'ajoute, chaque minute d'avance est déduite.")
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(.white.opacity(0.72))
                        }

                        HStack(spacing: 8) {
                            delayStatBox(label: "Retard max", value: "+\(snapshot.maxDelayMinutes)m", tint: IdelisPalette.idelisT2Orange)
                            delayStatBox(label: "En retard", value: "\(snapshot.delayedCount)", tint: IdelisPalette.statusDelayedDark)
                            delayStatBox(label: "À l'heure", value: "\(snapshot.onTimeCount)", tint: IdelisPalette.statusGreenDark)
                            delayStatBox(label: "En avance", value: "\(snapshot.earlyCount)", tint: IdelisPalette.idelisL5Cyan)
                        }
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }

    private func delayStatBox(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(IdelisFont.title(15.5, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // Slide 5: Comparaison année N vs N-1 (4 cartes : ouvertures, arrêt, ligne, retards)
    private func comparisonSlide(_ comp: YearComparisonSummary) -> some View {
        let prevYearStr = String(comp.previousYear)
        let currYearStr = String(comp.currentYear)
        let pctText = comp.openingsPercentChange.map { $0 > 0 ? "+\($0) %" : "\($0) %" }
        let diffText = comp.openingsDelta > 0
            ? "+\(comp.openingsDelta) ouvertures"
            : (comp.openingsDelta < 0 ? "\(comp.openingsDelta) ouvertures" : "Identique à \(prevYearStr)")
        let prevDelayStr = comp.previousCumulativeDelayMinutes > 0
            ? "+\(comp.previousCumulativeDelayMinutes) min"
            : "\(comp.previousCumulativeDelayMinutes) min"
        let currDelayStr = comp.currentCumulativeDelayMinutes > 0
            ? "+\(comp.currentCumulativeDelayMinutes) min"
            : "\(comp.currentCumulativeDelayMinutes) min"
        let delayDelta = comp.currentCumulativeDelayMinutes - comp.previousCumulativeDelayMinutes
        let delayDeltaStr = delayDelta > 0
            ? "+\(delayDelta) min de retard"
            : (delayDelta < 0 ? "\(delayDelta) min (mieux)" : "Identique à \(prevYearStr)")

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                VStack(spacing: 8) {
                    storyPillBadge("\(prevYearStr) VS \(currYearStr)", accent: primaryAccent)
                    Text("Votre année en évolution")
                        .font(IdelisFont.title(24, weight: .bold))
                        .foregroundStyle(.white)
                    if presentation.isCurrentYear {
                        Text("Année \(currYearStr) en cours (données incomplètes)")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                .padding(.bottom, 4)

                // Carte 1: Ouvertures
                storyGlassCard(accent: primaryAccent) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("OUVERTURES DE L'APPLICATION")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(primaryAccent.opacity(0.95))
                            Text(pctText ?? diffText)
                                .font(IdelisFont.title(24, weight: .bold))
                                .foregroundStyle(.white)
                            Text("\(comp.previousOpenings) (\(prevYearStr)) → \(comp.currentOpenings) (\(currYearStr)) • \(diffText)")
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                        Spacer()
                        ZStack {
                            Circle()
                                .fill((comp.openingsDelta >= 0 ? IdelisPalette.statusGreenDark : IdelisPalette.idelisT2Orange).opacity(0.2))
                                .frame(width: 44, height: 44)
                            Image(systemName: comp.openingsDelta >= 0 ? "arrow.up.right" : "arrow.down.right")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(comp.openingsDelta >= 0 ? IdelisPalette.statusGreenDark : IdelisPalette.idelisT2Orange)
                        }
                    }
                }

                // Carte 2: Arrêt favori
                storyGlassCard(accent: primaryAccent) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ARRÊT FAVORI")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(primaryAccent.opacity(0.95))

                        let prevName = comp.previousFavoriteStop?.stopName ?? "—"
                        let currName = comp.currentFavoriteStop?.stopName ?? "—"
                        if comp.stopChanged {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.left.arrow.right")
                                    .foregroundStyle(IdelisPalette.idelisGold)
                                Text("\(prevName) → \(currName)")
                                    .font(IdelisFont.title(15.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Text("Nouveau repère cette année !")
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(.white.opacity(0.76))
                        } else {
                            Text(currName)
                                .font(IdelisFont.title(16, weight: .bold))
                                .foregroundStyle(.white)
                            Text("Fidèle au même arrêt qu'en \(prevYearStr)")
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(.white.opacity(0.76))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Carte 3: Ligne favorite
                storyGlassCard(accent: primaryAccent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("LIGNE FAVORITE")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(primaryAccent.opacity(0.95))

                        if comp.lineChanged, let prevLine = comp.previousFavoriteLine, let currLine = comp.currentFavoriteLine {
                            HStack(spacing: 10) {
                                lineMiniPill(prevLine)
                                Image(systemName: "arrow.right")
                                    .foregroundStyle(.white.opacity(0.8))
                                lineMiniPill(currLine)
                            }
                            Text("Changement de ligne n° 1 entre \(prevYearStr) et \(currYearStr)")
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(.white.opacity(0.76))
                        } else if let currLine = comp.currentFavoriteLine {
                            HStack(spacing: 10) {
                                lineMiniPill(currLine)
                                Text("Toujours votre n° 1 depuis \(prevYearStr)")
                                    .font(IdelisFont.body(13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.88))
                            }
                        } else {
                            Text("Pas assez de trajets comparables sur la ligne.")
                                .font(IdelisFont.body(12))
                                .foregroundStyle(.white.opacity(0.76))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Carte 4: Retards cumulés comparatifs
                storyGlassCard(accent: primaryAccent) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RETARDS CUMULÉS")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(primaryAccent.opacity(0.95))
                        Text("\(prevDelayStr) → \(currDelayStr)")
                            .font(IdelisFont.title(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("\(prevYearStr) vs \(currYearStr) • \(delayDeltaStr)")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 24)
        }
    }

    private func lineMiniPill(_ line: RankedLineStat) -> some View {
        HStack(spacing: 6) {
            LineIconBadge(
                lineRef: line.lineRef,
                iconUrl: line.iconUrl,
                routeColorHex: line.colorHex,
                routeTextColorHex: line.textColorHex,
                size: 26
            )
            Text(line.lineName)
                .font(IdelisFont.label(13, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // Slide 6: Carte finale façon Spotify Wrapped + partage image
    private var finalSummarySlide: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                summaryCardView

                HStack(spacing: 10) {
                    if let uiImg = renderedUiImage, let img = renderedShareImage {
                        ShareLink(
                            item: Image(uiImage: uiImg),
                            preview: SharePreview("Mon Fébus Wrapped \(String(snapshot.year))", image: img)
                        ) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 16, weight: .bold))
                                Text("Partager l'image")
                                    .font(IdelisFont.label(15, weight: .bold))
                            }
                            .foregroundStyle(favoriteLineTextColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(favoriteLineColor)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var summaryCardView: some View {
        let signedDelay = snapshot.cumulativeDelayMinutes > 0
            ? "+\(snapshot.cumulativeDelayMinutes) min"
            : "\(snapshot.cumulativeDelayMinutes) min"

        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MON FÉBUS • \(String(snapshot.year))")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(favoriteLineColor)
                    Text("Mon Récap de l'année")
                        .font(IdelisFont.title(20, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "trophy.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(IdelisPalette.idelisGold)
            }

            // Bandeau Ligne Favorite
            HStack(spacing: 12) {
                if let fav = snapshot.favoriteLine {
                    LineIconBadge(
                        lineRef: fav.lineRef,
                        iconUrl: fav.iconUrl,
                        routeColorHex: fav.colorHex,
                        routeTextColorHex: fav.textColorHex,
                        size: 48
                    )
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(favoriteLineColor.opacity(0.4))
                            .frame(width: 48, height: 48)
                        Image(systemName: "bus.fill")
                            .foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("LIGNE FAVORITE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(snapshot.favoriteLine?.lineName ?? "En attente de trajets")
                        .font(IdelisFont.title(16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(12)
            .background(favoriteLineColor.opacity(0.20))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(favoriteLineColor.opacity(0.5), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            // Grille 2x2 chiffres clés
            HStack(spacing: 10) {
                summaryGridCell(label: "OUVERTURES", value: "\(snapshot.totalOpenings)")
                summaryGridCell(label: "CRÉNEAU FAVORI", value: snapshot.favoriteTimeSlot.shortLabel)
            }
            HStack(spacing: 10) {
                summaryGridCell(label: "ARRÊT N° 1", value: snapshot.topStops.first?.stopName ?? "—")
                summaryGridCell(label: "RETARD CUMULÉ", value: signedDelay)
            }

            // Top 3 des arrêts
            if !snapshot.topStops.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TOP 3 DES ARRÊTS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                    ForEach(Array(snapshot.topStops.prefix(3).enumerated()), id: \.element.id) { idx, stop in
                        HStack {
                            Text("#\(idx + 1)  \(stop.stopName)")
                                .font(IdelisFont.body(12.5, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer()
                            Text("\(stop.count)×")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Text("Réseau Idelis • Pau Béarn Pyrénées")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.52))
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [favoriteLineColor.opacity(0.22), Color(hex: "0E1525")],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [favoriteLineColor.opacity(0.85), IdelisPalette.idelisT1Blue.opacity(0.65)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        )
    }

    private func summaryGridCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
            Text(value)
                .font(IdelisFont.title(15.5, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Helpers

    private func storyPillBadge(_ text: String, accent: Color) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(accent.opacity(0.24))
            .overlay(Capsule().stroke(accent.opacity(0.65), lineWidth: 1))
            .clipShape(Capsule())
    }

    private func storyGlassCard<Content: View>(accent: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.09))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.opacity(0.32), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @MainActor
    private func renderShareCard() {
        let renderer = ImageRenderer(
            content: summaryCardView
                .frame(width: 340)
                .padding(16)
                .background(Color(hex: "0A0E17"))
        )
        renderer.scale = 3
        if let uiImage = renderer.uiImage {
            renderedUiImage = uiImage
            renderedShareImage = Image(uiImage: uiImage)
        }
    }
}
