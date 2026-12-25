import SwiftUI

struct WelcomeView: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            IdelisPalette.background(dark: isDark)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 32)

                    // Squircle 68x68 matching WelcomeScreen.kt
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(IdelisPalette.primaryContainer(dark: isDark))
                            .frame(width: 68, height: 68)
                        BusFrontIcon(color: IdelisPalette.primaryGreen)
                            .frame(width: 36, height: 36)
                    }

                    Spacer().frame(height: 14)

                    Text("BIENVENUE SUR MON FÉBUS")
                        .font(IdelisFont.title(24, weight: .semibold))
                        .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                        .multilineTextAlignment(.center)

                    Spacer().frame(height: 6)

                    Text("Les prochains bus du réseau Idelis en temps réel, instantanément.")
                        .font(IdelisFont.body(14.4))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                        .multilineTextAlignment(.center)

                    Spacer().frame(height: 10)

                    Text("Première ouverture : téléchargement des lignes, arrêts et horaires pour que les prochains démarrages soient ultra-rapides.")
                        .font(IdelisFont.body(11.5))
                        .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)

                    Spacer().frame(height: 18)

                    // Progress Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(statusTitle.uppercased())
                                .font(IdelisFont.label(12, weight: .semibold))
                                .foregroundStyle(
                                    viewModel.welcomeState.isCompleted && viewModel.welcomeState.hasPartialError
                                        ? IdelisPalette.statusDelayed
                                        : IdelisPalette.onSurface(dark: isDark)
                                )
                            Spacer()
                            Text("\(Int(viewModel.welcomeState.progress * 100)) %")
                                .font(IdelisFont.label(12, weight: .semibold))
                                .foregroundStyle(IdelisPalette.primaryGreen)
                        }

                        ProgressView(value: min(max(viewModel.welcomeState.progress, 0), 1))
                            .tint(IdelisPalette.primaryGreen)
                            .animation(.easeInOut(duration: 0.32), value: viewModel.welcomeState.progress)

                        VStack(alignment: .leading, spacing: 12) {
                            stepRow(
                                title: "Lignes & icônes officielles",
                                done: viewModel.welcomeState.routesDone,
                                isRunning: viewModel.welcomeState.isRunning,
                                hasError: viewModel.welcomeState.isCompleted && !viewModel.welcomeState.routesDone
                            )
                            stepRow(
                                title: "Arrêts du réseau",
                                done: viewModel.welcomeState.stopsDone,
                                isRunning: viewModel.welcomeState.isRunning,
                                hasError: viewModel.welcomeState.isCompleted && !viewModel.welcomeState.stopsDone
                            )
                            stepRow(
                                title: "Horaires complets (GTFS)",
                                done: viewModel.welcomeState.gtfsDone,
                                isRunning: viewModel.welcomeState.isRunning,
                                hasError: viewModel.welcomeState.isCompleted && !viewModel.welcomeState.gtfsDone
                            )
                            stepRow(
                                title: "Prochains passages en direct",
                                done: viewModel.welcomeState.departuresDone,
                                isRunning: viewModel.welcomeState.isRunning,
                                hasError: viewModel.welcomeState.isCompleted && !viewModel.welcomeState.departuresDone
                            )
                        }
                        .padding(.top, 4)

                        if viewModel.welcomeState.isCompleted,
                           viewModel.welcomeState.hasPartialError,
                           let err = viewModel.welcomeState.errorMessage,
                           !err.isEmpty {
                            Text(err)
                                .font(IdelisFont.body(11.5))
                                .foregroundStyle(IdelisPalette.onErrorContainer(dark: isDark))
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(IdelisPalette.errorContainer(dark: isDark))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(18)
                    .background(IdelisPalette.surfaceContainerLow(dark: isDark))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Spacer().frame(height: 24)

                    if viewModel.welcomeState.isCompleted {
                        Button {
                            IdelisHaptics.mediumImpact()
                            viewModel.completeWelcomeScreen()
                        } label: {
                            HStack(spacing: 8) {
                                Text("VOIR LES PROCHAINS BUS")
                                    .font(IdelisFont.title(15.5, weight: .semibold))
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(IdelisPalette.primaryGreen)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        if viewModel.welcomeState.hasPartialError {
                            Button {
                                IdelisHaptics.lightImpact()
                                viewModel.retryWelcomeDownload()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("RÉESSAYER")
                                        .font(IdelisFont.label(14, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(IdelisPalette.outline(dark: isDark), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                            .padding(.top, 10)
                        }
                    } else {
                        Button {
                            viewModel.completeWelcomeScreen()
                        } label: {
                            Text("CONTINUER SANS ATTENDRE")
                                .font(IdelisFont.label(13.5, weight: .semibold))
                                .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 520)
            }
        }
    }

    private var statusTitle: String {
        if viewModel.welcomeState.isCompleted && !viewModel.welcomeState.hasPartialError {
            return "Tout est prêt !"
        }
        if viewModel.welcomeState.isCompleted && viewModel.welcomeState.hasPartialError {
            return "Téléchargement partiel"
        }
        return viewModel.welcomeState.currentStepText
    }

    private func stepRow(title: String, done: Bool, isRunning: Bool, hasError: Bool) -> some View {
        HStack(spacing: 12) {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 19))
                    .foregroundStyle(IdelisPalette.primaryGreen)
            } else if hasError {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 19))
                    .foregroundStyle(IdelisPalette.statusDelayed)
            } else if isRunning {
                ProgressView()
                    .controlSize(.small)
                    .tint(IdelisPalette.primaryGreen)
                    .frame(width: 19, height: 19)
            } else {
                Image(systemName: "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(IdelisPalette.onSurfaceVariant(dark: isDark))
            }
            Text(title)
                .font(IdelisFont.body(13.5, weight: done ? .semibold : .regular))
                .foregroundStyle(done ? IdelisPalette.onSurface(dark: isDark) : IdelisPalette.onSurfaceVariant(dark: isDark))
            Spacer()
        }
    }
}
