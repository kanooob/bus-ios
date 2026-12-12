import SwiftUI

struct WelcomeView: View {
    @ObservedObject var viewModel: TransitBoardViewModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)

            VStack(spacing: 8) {
                Text("Bienvenue sur Mon Fébus")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)

                Text("Les prochains bus du réseau Idelis en temps réel, instantanément.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            VStack(alignment: .leading, spacing: 14) {
                stepRow(title: "Lignes & icônes officielles", done: viewModel.welcomeState.routesDone)
                stepRow(title: "Arrêts du réseau", done: viewModel.welcomeState.stopsDone)
                stepRow(title: "Prochains passages en direct", done: viewModel.welcomeState.departuresDone)
            }
            .padding(20)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 24)

            VStack(spacing: 8) {
                ProgressView(value: viewModel.welcomeState.progress)
                    .tint(IdelisThemeColors.primaryGreen)
                    .padding(.horizontal, 32)
                Text(viewModel.welcomeState.currentStepText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    viewModel.completeWelcomeScreen()
                } label: {
                    Text(viewModel.welcomeState.isCompleted ? "Voir les prochains bus" : "Continuer sans attendre")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(IdelisThemeColors.primaryGreen)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
    }

    private func stepRow(title: String, done: Bool) -> some View {
        HStack(spacing: 12) {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(IdelisThemeColors.statusGreen)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(title)
                .font(.subheadline.weight(.medium))
            Spacer()
        }
    }
}
