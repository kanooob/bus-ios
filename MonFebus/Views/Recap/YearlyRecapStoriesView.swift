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
            // Animated Gradient Background
            LinearGradient(
                colors: [
                    Color(hex: "090E17"),
                    primaryAccent.opacity(0.38),
                    secondaryAccent.opacity(0.24),
                    Color(hex: "0B111E")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.48), value: activeSlide)

            VStack(spacing: 0) {
                // Top progress bars + header
                progressBars
                    .padding(.horizontal, 14)
                    .padding(.top, 12)

                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption.bold())
                            .foregroundStyle(primaryAccent)
                        Text("Mon Fébus • Récap \(snapshot.year)")
                            .font(IdelisFont.label(13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.16))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                Spacer()

                // Active slide content
                slideContent
                    .padding(.horizontal, 24)
                    .id(activeSlide)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .trailing)),
                        removal: .opacity.combined(with: .move(edge: .leading))
                    ))

                Spacer()

                if activeSlide == .finalSummaryCard {
                    shareFooter
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                } else {
                    HStack {
                        Text("Appuyez sur les côtés pour naviguer")
                            .font(IdelisFont.body(11))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.bottom, 22)
                }
            }

            // Invisible tap zones (left/right) + hold-to-pause for story navigation
            if activeSlide != .finalSummaryCard {
                HStack(spacing: 0) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            IdelisHaptics.selection()
                            goPrevious()
                        }
                        .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
                            isHolding = pressing
                        }, perform: {})
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            IdelisHaptics.selection()
                            goNext()
                        }
                        .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
                            isHolding = pressing
                        }, perform: {})
                }
                .padding(.top, 72)
                .padding(.bottom, 70)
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
                    if value.translation.width < -50 {
                        goNext()
                    } else if value.translation.width > 50 {
                        goPrevious()
                    }
                }
        )
    }

    // MARK: - Progress & Navigation

    private var progressBars: some View {
        HStack(spacing: 4) {
            ForEach(0..<slides.count, id: \.self) { idx in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.25))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: barWidth(for: idx, totalWidth: geo.size.width))
                    }
                }
                .frame(height: 3)
            }
        }
    }

    private func barWidth(for index: Int, totalWidth: CGFloat) -> CGFloat {
        if index < currentIndex { return totalWidth }
        if index > currentIndex { return 0 }
        return totalWidth * CGFloat(min(max(progress, 0), 1))
    }

    private func goNext() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            if currentIndex < slides.count - 1 {
                currentIndex += 1
            }
        }
    }

    private func goPrevious() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            if currentIndex > 0 {
                currentIndex -= 1
            } else {
                progress = 0
            }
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
                try? await Task.sleep(nanoseconds: 95_000_000)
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
            summaryCardView
        }
    }

    private var openingsSlide: some View {
        VStack(spacing: 20) {
            Image(systemName: "clock.fill")
                .font(.system(size: 38))
                .foregroundStyle(primaryAccent)

            Text("Cette année, vous avez ouvert l'app")
                .font(IdelisFont.body(15))
                .foregroundStyle(.white.opacity(0.8))

            Text("\(snapshot.totalOpenings)")
                .font(IdelisFont.title(68, weight: .bold))
                .foregroundStyle(.white)

            Text(snapshot.totalOpenings > 1 ? "fois" : "fois")
                .font(IdelisFont.title(22, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))

            VStack(spacing: 8) {
                Text("Créneau favori : \(snapshot.favoriteTimeSlot.label)")
                    .font(IdelisFont.title(16, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                if let peakDay = snapshot.favoriteTimeSlot.peakDayLabel {
                    Text("Jour le plus actif : \(peakDay)")
                        .font(IdelisFont.body(13))
                        .foregroundStyle(.white.opacity(0.75))
                }
                hourlyChart
                    .padding(.top, 8)
            }
            .padding(16)
            .background(Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var hourlyChart: some View {
        let maxVal = max(1, snapshot.hourlyDistribution.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<24, id: \.self) { hour in
                let val = snapshot.hourlyDistribution[hour]
                let ratio = CGFloat(val) / CGFloat(maxVal)
                RoundedRectangle(cornerRadius: 2)
                    .fill(hour == snapshot.favoriteTimeSlot.peakHour ? Color.white : primaryAccent.opacity(0.7))
                    .frame(height: max(4, 48 * ratio))
            }
        }
        .frame(height: 52)
    }

    private var topStopsSlide: some View {
        VStack(spacing: 18) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 38))
                .foregroundStyle(IdelisPalette.idelisGold)

            Text("Vos arrêts les plus consultés")
                .font(IdelisFont.title(24, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            if snapshot.topStops.isEmpty {
                Text("Continuez à utiliser Mon Fébus pour découvrir votre Top 3.")
                    .font(IdelisFont.body(14))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(snapshot.topStops.enumerated()), id: \.element.id) { idx, stop in
                        HStack(spacing: 14) {
                            Text("#\(idx + 1)")
                                .font(IdelisFont.title(20, weight: .bold))
                                .foregroundStyle(idx == 0 ? IdelisPalette.idelisGold : .white.opacity(0.85))
                                .frame(width: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stop.stopName)
                                    .font(IdelisFont.title(16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(stop.count) consultation\(stop.count > 1 ? "s" : "")")
                                    .font(IdelisFont.body(12))
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                            Spacer()
                        }
                        .padding(14)
                        .background(Color.white.opacity(idx == 0 ? 0.18 : 0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }

    private var favoriteLineSlide: some View {
        VStack(spacing: 20) {
            Text("Votre ligne numéro 1")
                .font(IdelisFont.title(24, weight: .bold))
                .foregroundStyle(.white)

            if let fav = snapshot.favoriteLine {
                LineIconBadge(
                    lineRef: fav.lineRef,
                    iconUrl: fav.iconUrl,
                    routeColorHex: fav.colorHex,
                    routeTextColorHex: fav.textColorHex,
                    size: 96
                )
                .shadow(color: favoriteLineColor.opacity(0.6), radius: 22)

                Text(fav.lineName)
                    .font(IdelisFont.title(32, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(fav.count) passage\(fav.count > 1 ? "s" : "") observé\(fav.count > 1 ? "s" : "")")
                    .font(IdelisFont.body(15))
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                Image(systemName: "bus.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(.white.opacity(0.8))
                Text("Aucune ligne enregistrée pour l'instant.")
                    .font(IdelisFont.body(14))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    private var delaySlide: some View {
        let total = snapshot.cumulativeDelayMinutes
        return VStack(spacing: 18) {
            Image(systemName: total > 0 ? "hourglass" : "checkmark.seal.fill")
                .font(.system(size: 40))
                .foregroundStyle(primaryAccent)

            Text("Bilan ponctualité")
                .font(IdelisFont.title(24, weight: .bold))
                .foregroundStyle(.white)

            Text(total > 0 ? "+\(total) min" : "\(total) min")
                .font(IdelisFont.title(52, weight: .bold))
                .foregroundStyle(.white)

            Text(total > 0
                 ? "de retard cumulé sur les passages observés"
                 : "cumulées cette année, plutôt ponctuel !")
                .font(IdelisFont.body(14))
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                statPill(label: "À l'heure", value: "\(snapshot.onTimeCount)", color: IdelisPalette.statusGreenDark)
                statPill(label: "En retard", value: "\(snapshot.delayedCount)", color: IdelisPalette.statusDelayedDark)
                statPill(label: "Record", value: "+\(snapshot.maxDelayMinutes)m", color: IdelisPalette.idelisT2Orange)
            }
            .padding(.top, 8)
        }
    }

    private func statPill(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(IdelisFont.title(18, weight: .bold))
                .foregroundStyle(color)
            Text(label)
                .font(IdelisFont.body(11))
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func comparisonSlide(_ comp: YearComparisonSummary) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 36))
                .foregroundStyle(primaryAccent)

            Text("\(comp.previousYear) vs \(comp.currentYear)")
                .font(IdelisFont.title(26, weight: .bold))
                .foregroundStyle(.white)

            VStack(spacing: 12) {
                HStack {
                    Text("Ouvertures")
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text("\(comp.previousOpenings) → \(comp.currentOpenings)")
                        .font(IdelisFont.title(16, weight: .bold))
                        .foregroundStyle(.white)
                }
                if let pct = comp.openingsPercentChange {
                    Text(pct >= 0 ? "+\(pct)% par rapport à \(comp.previousYear)" : "\(pct)% par rapport à \(comp.previousYear)")
                        .font(IdelisFont.body(13))
                        .foregroundStyle(pct >= 0 ? IdelisPalette.statusGreenDark : IdelisPalette.statusDelayedDark)
                }
            }
            .padding(18)
            .background(Color.white.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var summaryCardView: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MON FÉBUS")
                        .font(IdelisFont.label(11, weight: .bold))
                        .foregroundStyle(favoriteLineColor)
                    Text("Récap \(snapshot.year)")
                        .font(IdelisFont.title(24, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                if let fav = snapshot.favoriteLine {
                    LineIconBadge(
                        lineRef: fav.lineRef,
                        iconUrl: fav.iconUrl,
                        routeColorHex: fav.colorHex,
                        routeTextColorHex: fav.textColorHex,
                        size: 48
                    )
                }
            }

            Divider().background(Color.white.opacity(0.2))

            VStack(alignment: .leading, spacing: 10) {
                summaryRow(label: "Ouvertures", value: "\(snapshot.totalOpenings)")
                summaryRow(label: "Arrêt #1", value: snapshot.topStops.first?.stopName ?? "—")
                summaryRow(label: "Ligne #1", value: snapshot.favoriteLine?.lineName ?? "—")
                summaryRow(label: "Créneau favori", value: snapshot.favoriteTimeSlot.shortLabel)
                summaryRow(label: "Retard cumulé", value: "\(snapshot.cumulativeDelayMinutes) min")
            }
        }
        .padding(22)
        .background(
            LinearGradient(
                colors: [Color(hex: "111827"), favoriteLineColor.opacity(0.28)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
    }

    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(IdelisFont.body(13))
                .foregroundStyle(.white.opacity(0.72))
            Spacer()
            Text(value)
                .font(IdelisFont.title(14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    private var shareFooter: some View {
        HStack(spacing: 12) {
            if let uiImg = renderedUiImage, let img = renderedShareImage {
                ShareLink(
                    item: Image(uiImage: uiImg),
                    preview: SharePreview("Mon Fébus Récap \(snapshot.year)", image: img)
                ) {
                    Label("Partager mon récap", systemImage: "square.and.arrow.up")
                        .font(IdelisFont.label(15, weight: .bold))
                        .foregroundStyle(Color(hex: "111111"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(favoriteLineColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Button {
                dismiss()
            } label: {
                Text("Fermer")
                    .font(IdelisFont.label(15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(Color.white.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    @MainActor
    private func renderShareCard() {
        let renderer = ImageRenderer(content: summaryCardView.frame(width: 340).padding(16).background(Color(hex: "090E17")))
        renderer.scale = 3
        if let uiImage = renderer.uiImage {
            renderedUiImage = uiImage
            renderedShareImage = Image(uiImage: uiImage)
        }
    }
}
