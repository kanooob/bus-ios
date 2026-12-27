import Foundation
import UIKit

/// Service discret et silencieux envoyant au maximum 1 ping anonyme par jour vers le Worker
/// Cloudflare stats (aligné sur la version Android `UsageStatsPingService`), uniquement si
/// l'option est activée dans les paramètres.
final class UsageStatsPingService {
    static let shared = UsageStatsPingService()
    static let basePingURL = "https://stats.galaxie.workers.dev/ping"
    static let defaultTimeout: TimeInterval = 5
    static let defaultDelaySeconds: TimeInterval = 4

    private let session: URLSession
    private let preferences: PreferencesManager

    init(session: URLSession? = nil, preferences: PreferencesManager = .shared) {
        self.preferences = preferences
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = Self.defaultTimeout
            config.timeoutIntervalForResource = Self.defaultTimeout
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.httpCookieAcceptPolicy = .never
            config.httpShouldSetCookies = false
            self.session = URLSession(configuration: config)
        }
    }

    static func currentDayKey(date: Date = Date()) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }

    static func resolveAppVersion(bundle: Bundle = .main) -> String {
        let shortVersion = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let version = shortVersion.isEmpty ? "unknown" : shortVersion
        return "ios-\(version)"
    }

    @MainActor
    static func resolveOSVersion() -> String {
        let version = UIDevice.current.systemVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        return version.isEmpty ? "unknown" : version
    }

    static func buildPingURL(appVersion: String, osVersion: String) -> URL? {
        guard var components = URLComponents(string: basePingURL) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "app_v", value: appVersion),
            URLQueryItem(name: "os_v", value: osVersion)
        ]
        return components.url
    }

    /// Lance un ping POST asynchrone en tâche de fond (1 fois par jour maximum, si activé).
    func sendPingInBackground(delaySeconds: TimeInterval = defaultDelaySeconds) {
        guard preferences.usageStatsEnabled else { return }
        let today = Self.currentDayKey()
        guard preferences.lastUsageStatsPingDate != today else { return }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            if delaySeconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }
            // Re-vérifier après le délai au cas où l'utilisateur aurait désactivé l'option
            guard self.preferences.usageStatsEnabled else { return }
            guard self.preferences.lastUsageStatsPingDate != today else { return }

            self.preferences.lastUsageStatsPingDate = today
            let appVersion = Self.resolveAppVersion()
            let osVersion = await Self.resolveOSVersion()
            await self.sendPing(appVersion: appVersion, osVersion: osVersion)
        }
    }

    /// Envoie le ping vers le Worker Cloudflare et échoue silencieusement en cas d'erreur.
    func sendPing(appVersion: String, osVersion: String) async {
        guard let url = Self.buildPingURL(appVersion: appVersion, osVersion: osVersion) else {
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.defaultTimeout

        do {
            let (_, response) = try await session.data(for: request)
            if let httpResponse = response as? HTTPURLResponse,
               !(200...299).contains(httpResponse.statusCode) {
                return
            }
            // Réponse attendue : 204 No Content (aucun corps JSON à parser).
        } catch {
            // Silencieux en cas d'erreur réseau, mode hors ligne, timeout ou annulation.
        }
    }
}
