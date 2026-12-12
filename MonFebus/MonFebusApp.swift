import SwiftUI

@main
struct MonFebusApp: App {
    @StateObject private var viewModel = TransitBoardViewModel()

    private var colorScheme: ColorScheme? {
        switch viewModel.themeMode {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if viewModel.showWelcomeScreen {
                    WelcomeView(viewModel: viewModel)
                } else {
                    TransitBoardView(viewModel: viewModel)
                }
            }
            .preferredColorScheme(colorScheme)
            .tint(IdelisThemeColors.primaryGreen)
            .onOpenURL { url in
                handleDeepLink(url)
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "monfebus" else { return }
        if url.host == "stop", let stopId = url.pathComponents.dropFirst().first {
            if let found = viewModel.allStops.first(where: { $0.stopId == stopId }) {
                viewModel.selectStop(found)
            }
        }
    }
}
