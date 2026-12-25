import SwiftUI

@main
struct MonFebusApp: App {
    @StateObject private var viewModel = TransitBoardViewModel()
    @Environment(\.scenePhase) private var scenePhase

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
            .tint(IdelisPalette.primaryGreen)
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    viewModel.handleAppBecameActive()
                case .background, .inactive:
                    viewModel.isAutoRefreshPaused = true
                @unknown default:
                    break
                }
            }
        }
    }
}
