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
                    Spacer(minLength: 24)

                    // Squircle 68x68 matching WelcomeScreen.kt
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(IdelisPalette.primaryContainer(dark: isDark))
                            .frame(width: 68, height: 68)
                        Image(systemName: "bus.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(IdelisPalette.primaryGreen)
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
                                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
                            Spacer()
                            Text("\(Int(viewModel.welcomeState.progress * 100)) %")
                                .font(IdelisFont.label(12, weight: .semibold))
                                .foregroundStyle(IdelisPalette.primaryGreen)
                        }

                        ProgressView(value: viewModel.welcomeState.progress)
                            .tint(IdelisPalette.primaryGreen)

                        VStack(alignment: .leading, spacing: 12) {
                            stepRow(title: "Lignes & icônes officielles", done: viewModel.welcomeState.routesDone)
                            stepRow(title: "Arrêts du réseau", done: viewModel.welcomeState.stopsDone)
                            stepRow(title: "Horaires complets (GTFS)", done: viewModel.welcomeState.gtfsDone)
                            stepRow(title: "Prochains passages en direct", done: viewModel.welcomeState.departuresDone)
                        }
                        .padding(.top, 4)
                    }
                    .padding(18)
                    .background(IdelisPalette.surfaceContainerLow(dark: isDark))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Spacer().frame(height: 24)

                    Button {
                        viewModel.completeWelcomeScreen()
                    } label: {
                        HStack(spacing: 8) {
                            Text(viewModel.welcomeState.isCompleted ? "Voir les prochains bus" : "Continuer sans attendre")
                                .font(IdelisFont.label(15, weight: .semibold))
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(IdelisPalette.primaryGreen)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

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

    private func stepRow(title: String, done: Bool) -> some View {
        HStack(spacing: 12) {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(IdelisPalette.statusGreen)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(title)
                .font(IdelisFont.body(13.5))
                .foregroundStyle(IdelisPalette.onSurface(dark: isDark))
            Spacer()
        }
    }
}
