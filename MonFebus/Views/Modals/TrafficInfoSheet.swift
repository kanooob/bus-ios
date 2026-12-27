import SwiftUI
import AVFoundation

private final class HornPlaybackController: NSObject, ObservableObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var isHolding = false

    func prepare() {
        guard player == nil else { return }
        guard let url = Bundle.main.url(forResource: "gong_pi_ton_bus", withExtension: "mp3") else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.delegate = self
            newPlayer.numberOfLoops = -1
            newPlayer.prepareToPlay()
            self.player = newPlayer
        } catch {
            self.player = nil
        }
    }

    func start() {
        isHolding = true
        if player == nil {
            prepare()
        }
        guard let player else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Continue attempting playback
        }
        player.currentTime = 0
        player.numberOfLoops = -1
        if !player.isPlaying {
            player.play()
        }
    }

    func stop() {
        isHolding = false
        guard let player else { return }
        if player.isPlaying {
            player.pause()
        }
        player.currentTime = 0
        player.prepareToPlay()
    }

    func release() {
        stop()
        player?.stop()
        player = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if isHolding {
            player.currentTime = 0
            player.play()
        }
    }
}

struct TrafficInfoSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var isHornPressed = false
    @StateObject private var hornController = HornPlaybackController()

    private var isDark: Bool { colorScheme == .dark }
    private var bgColor: Color { IdelisPalette.surfaceContainerHigh(dark: isDark) }
    private var cardColor: Color { IdelisPalette.surfaceContainerLow(dark: isDark) }
    private var textPrimary: Color { IdelisPalette.onSurface(dark: isDark) }
    private var textMuted: Color { IdelisPalette.onSurfaceVariant(dark: isDark) }
    private var borderColor: Color { IdelisPalette.outline(dark: isDark) }

    var body: some View {
        VStack(spacing: 0) {
            // En-tête Info Trafic + Refresh + Klaxon + Fermer
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(IdelisPalette.primaryGreen)
                    Text("INFO TRAFIC")
                        .font(IdelisFont.title(20, weight: .semibold))
                        .foregroundStyle(textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Actualiser
                Button {
                    IdelisHaptics.lightImpact()
                    Task { await viewModel.refreshTrafficAlerts() }
                } label: {
                    if viewModel.isTrafficLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(IdelisPalette.primaryGreen)
                            .frame(width: 40, height: 40)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(textPrimary)
                            .frame(width: 40, height: 40)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Actualiser les infos trafic")

                // Bouton Klaxon bus (maintenir appuyé !)
                ZStack {
                    Circle()
                        .fill(isHornPressed ? IdelisPalette.primaryGreen : IdelisPalette.primaryContainer(dark: isDark))
                        .frame(width: 38, height: 38)
                        .scaleEffect(isHornPressed ? 0.92 : 1.0)
                    Image(systemName: "megaphone.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isHornPressed ? .white : textPrimary)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !isHornPressed {
                                isHornPressed = true
                                IdelisHaptics.mediumImpact()
                                startHorn()
                            }
                        }
                        .onEnded { _ in
                            isHornPressed = false
                            stopHorn()
                        }
                )
                .accessibilityLabel("Klaxon bus")
                .accessibilityHint("Maintenir appuyé pour faire sonner le klaxon")

                // Fermer
                Button {
                    stopHorn()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(textPrimary)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            // Badge Période active (Orange / Bleue / Grise / Verte / Blanche)
            let periodColor = Color(hex: viewModel.activePeriod.colorHex, default: IdelisPalette.primaryGreen)
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(periodColor)
                        .frame(width: 10, height: 10)
                    Text(viewModel.activePeriod.label.uppercased())
                        .font(IdelisFont.label(11.5, weight: .semibold))
                        .foregroundStyle(textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(periodColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 10)

            // Liste des perturbations
            ScrollView {
                LazyVStack(spacing: 10) {
                    if viewModel.isTrafficLoading && viewModel.trafficAlerts.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().tint(IdelisPalette.primaryGreen)
                            Text("Chargement des alertes trafic...")
                                .font(IdelisFont.body(12.5))
                                .foregroundStyle(textMuted)
                        }
                        .padding(.vertical, 40)
                    } else if let err = viewModel.trafficErrorMessage, viewModel.trafficAlerts.isEmpty {
                        VStack(spacing: 10) {
                            Text(err)
                                .font(IdelisFont.body(12.5, weight: .semibold))
                                .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                                .multilineTextAlignment(.center)
                            Button("Réessayer") {
                                Task { await viewModel.refreshTrafficAlerts() }
                            }
                            .font(IdelisFont.label(13, weight: .bold))
                            .foregroundStyle(IdelisPalette.primaryGreen)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(IdelisPalette.primaryGreen.opacity(0.5), lineWidth: 1)
                            )
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(IdelisPalette.errorContainer(dark: isDark))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else if viewModel.trafficAlerts.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(IdelisPalette.statusGreen)
                            Text("Aucune perturbation signalée")
                                .font(IdelisFont.title(14.5, weight: .bold))
                                .foregroundStyle(textPrimary)
                            Text("Le réseau Idelis circule normalement selon idelis.fr.")
                                .font(IdelisFont.body(12))
                                .foregroundStyle(textMuted)
                                .multilineTextAlignment(.center)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity)
                        .background(IdelisPalette.statusGreen.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        if let err = viewModel.trafficErrorMessage {
                            HStack(spacing: 10) {
                                Text(err)
                                    .font(IdelisFont.body(11.5, weight: .semibold))
                                    .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button("Réessayer") {
                                    Task { await viewModel.refreshTrafficAlerts() }
                                }
                                .font(IdelisFont.label(12, weight: .bold))
                                .foregroundStyle(IdelisPalette.primaryGreen)
                            }
                            .padding(12)
                            .background(IdelisPalette.errorContainer(dark: isDark))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        ForEach(viewModel.trafficAlerts) { alert in
                            alertCard(alert)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .refreshable {
                await viewModel.refreshTrafficAlerts()
            }
        }
        .background(bgColor)
        .onAppear {
            hornController.prepare()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                isHornPressed = false
                hornController.stop()
            }
        }
        .onDisappear {
            isHornPressed = false
            hornController.release()
        }
    }

    private func alertCard(_ alert: TrafficAlert) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !alert.affectedLinePictos.isEmpty || !alert.affectedLines.isEmpty {
                WrappingHStack(horizontalSpacing: 6, verticalSpacing: 6) {
                    if !alert.affectedLinePictos.isEmpty {
                        ForEach(alert.affectedLinePictos, id: \.self) { pictoUrl in
                            if let url = URL(string: pictoUrl) {
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 28, height: 28)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    default:
                                        EmptyView()
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(alert.affectedLines, id: \.self) { line in
                            LineIconBadge(
                                lineRef: line,
                                iconUrl: IdelisRepository.shared.resolveLineIconUrl(lineRef: line),
                                routeColorHex: IdelisDefaults.lineColorHex(for: line),
                                routeTextColorHex: IdelisDefaults.contrastTextHex(for: IdelisDefaults.lineColorHex(for: line)),
                                size: 28
                            )
                        }
                    }
                }
            }

            Text(alert.title.uppercased())
                .font(IdelisFont.title(14, weight: .semibold))
                .foregroundStyle(textPrimary)

            if !alert.messageText.isEmpty {
                Text(alert.messageText)
                    .font(IdelisFont.body(12.5))
                    .foregroundStyle(textPrimary)
            }

            if shouldShowDate(alert.publishedDate) {
                Text(alert.publishedDate)
                    .font(IdelisFont.label(10.5, weight: .medium))
                    .foregroundStyle(textMuted)
            }

            if let link = alert.deviationLink, !link.isEmpty, let url = URL(string: link) {
                Link(destination: url) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 14, weight: .semibold))
                        Text("VOIR LE PLAN")
                            .font(IdelisFont.label(12.5, weight: .semibold))
                    }
                    .foregroundStyle(IdelisPalette.primaryGreen)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(IdelisPalette.primaryGreen.opacity(0.55), lineWidth: 1)
                    )
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardColor)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func shouldShowDate(_ raw: String) -> Bool {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return false }
        if clean == "en cours" || clean == "idelis.fr" { return false }
        if clean.hasPrefix("en cours") && clean.contains("idelis.fr") { return false }
        return true
    }

    private func startHorn() {
        hornController.start()
    }

    private func stopHorn() {
        isHornPressed = false
        hornController.stop()
    }
}
