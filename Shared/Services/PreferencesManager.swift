import Foundation

final class PreferencesManager {
    static let shared = PreferencesManager()
    static let appGroupId = "group.com.kanooob.monfebus"

    static let defaultWebUrl = "https://www.idelis.fr/?type=777"
    static let defaultGtfsZipUrl = "https://data.idelis.fr/api/explore/v2.1/catalog/datasets/fichier-des-donnees-theoriques-du-reseau-idelis-au-format-gtfs/exports/json/?lang=fr&timezone=Europe%2FParis"
    static let defaultSiriUrl = "https://api.idelis.fr/siri.svc"
    static let defaultGithubRepo = "kanooob/bus"

    private let defaults: UserDefaults

    private enum Keys {
        static let hasCompletedWelcome = "has_completed_welcome"
        static let lastSelectedStop = "last_selected_stop_snapshot"
        static let favoriteStopIds = "favorite_stop_ids"
        static let recentStopIds = "recent_stop_ids"
        static let savedStops = "saved_stops_cache"
        static let themeMode = "theme_mode"
        static let inAppRefresh = "in_app_refresh_frequency"
        static let widgetRefresh = "widget_refresh_frequency"
        static let gtfsSyncFrequency = "gtfs_sync_frequency"
        static let trafficRefreshFrequency = "traffic_refresh_frequency"
        static let trafficNotificationsEnabled = "traffic_notifications_enabled"
        static let lastGtfsSyncTimestamp = "last_gtfs_sync_timestamp"
        static let lastTrafficRefreshTimestamp = "last_traffic_refresh_timestamp"
        static let seenTrafficAlertIds = "seen_traffic_alert_ids"
        static let webMonitoringUrl = "web_monitoring_url"
        static let gtfsZipUrl = "gtfs_zip_url"
        static let siriSoapUrl = "siri_soap_url"
        static let widgetSelectedStop = "widget_selected_stop"
        static let widgetUseNearestStop = "widget_use_nearest_stop"
        static let lineIconsMap = "line_icons_map"
    }

    init(userDefaults: UserDefaults? = UserDefaults(suiteName: PreferencesManager.appGroupId)) {
        self.defaults = userDefaults ?? .standard
    }

    var hasCompletedWelcome: Bool {
        get { defaults.bool(forKey: Keys.hasCompletedWelcome) }
        set { defaults.set(newValue, forKey: Keys.hasCompletedWelcome) }
    }

    var themeMode: ThemeMode {
        get {
            guard let raw = defaults.string(forKey: Keys.themeMode),
                  let mode = ThemeMode(rawValue: raw) else { return .system }
            return mode
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.themeMode) }
    }

    var inAppRefreshFrequency: InAppRefreshFrequency {
        get {
            let val = defaults.object(forKey: Keys.inAppRefresh) as? Int ?? InAppRefreshFrequency.every1Min.rawValue
            return InAppRefreshFrequency(rawValue: val) ?? .every1Min
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.inAppRefresh) }
    }

    var widgetRefreshFrequency: WidgetRefreshFrequency {
        get {
            let val = defaults.object(forKey: Keys.widgetRefresh) as? Int ?? WidgetRefreshFrequency.every15Min.rawValue
            return WidgetRefreshFrequency(rawValue: val) ?? .every15Min
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.widgetRefresh) }
    }

    var gtfsSyncFrequency: GtfsSyncFrequency {
        get {
            guard let raw = defaults.string(forKey: Keys.gtfsSyncFrequency),
                  let freq = GtfsSyncFrequency(rawValue: raw) else { return .dailyOnOpen }
            return freq
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.gtfsSyncFrequency) }
    }

    var trafficRefreshFrequency: TrafficRefreshFrequency {
        get {
            guard let raw = defaults.string(forKey: Keys.trafficRefreshFrequency),
                  let freq = TrafficRefreshFrequency(rawValue: raw) else { return .every2Hours }
            return freq
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.trafficRefreshFrequency) }
    }

    var trafficNotificationsEnabled: Bool {
        get { defaults.bool(forKey: Keys.trafficNotificationsEnabled) }
        set { defaults.set(newValue, forKey: Keys.trafficNotificationsEnabled) }
    }

    var lastGtfsSyncTimestamp: TimeInterval {
        get { defaults.double(forKey: Keys.lastGtfsSyncTimestamp) }
        set { defaults.set(newValue, forKey: Keys.lastGtfsSyncTimestamp) }
    }

    var lastTrafficRefreshTimestamp: TimeInterval {
        get { defaults.double(forKey: Keys.lastTrafficRefreshTimestamp) }
        set { defaults.set(newValue, forKey: Keys.lastTrafficRefreshTimestamp) }
    }

    var webMonitoringUrl: String {
        get { defaults.string(forKey: Keys.webMonitoringUrl) ?? Self.defaultWebUrl }
        set { defaults.set(newValue, forKey: Keys.webMonitoringUrl) }
    }

    var gtfsZipUrl: String {
        get { defaults.string(forKey: Keys.gtfsZipUrl) ?? Self.defaultGtfsZipUrl }
        set { defaults.set(newValue, forKey: Keys.gtfsZipUrl) }
    }

    var siriSoapUrl: String {
        get { defaults.string(forKey: Keys.siriSoapUrl) ?? Self.defaultSiriUrl }
        set { defaults.set(newValue, forKey: Keys.siriSoapUrl) }
    }

    var lastSelectedStop: GtfsStop? {
        get {
            guard let data = defaults.data(forKey: Keys.lastSelectedStop) else { return nil }
            return try? JSONDecoder().decode(GtfsStop.self, from: data)
        }
        set {
            if let stop = newValue, let data = try? JSONEncoder().encode(stop) {
                defaults.set(data, forKey: Keys.lastSelectedStop)
            }
        }
    }

    var widgetSelectedStop: GtfsStop {
        get {
            if let data = defaults.data(forKey: Keys.widgetSelectedStop),
               let stop = try? JSONDecoder().decode(GtfsStop.self, from: data) {
                return stop
            }
            return lastSelectedStop ?? IdelisDefaults.defaultInitialStop
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.widgetSelectedStop)
            }
        }
    }

    var widgetUseNearestStop: Bool {
        get { defaults.bool(forKey: Keys.widgetUseNearestStop) }
        set { defaults.set(newValue, forKey: Keys.widgetUseNearestStop) }
    }

    var favoriteStopIds: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.favoriteStopIds) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.favoriteStopIds) }
    }

    var recentStopIds: [String] {
        get { defaults.stringArray(forKey: Keys.recentStopIds) ?? [] }
        set { defaults.set(Array(newValue.prefix(15)), forKey: Keys.recentStopIds) }
    }

    var seenTrafficAlertIds: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.seenTrafficAlertIds) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.seenTrafficAlertIds) }
    }

    var savedStops: [GtfsStop] {
        get {
            guard let data = defaults.data(forKey: Keys.savedStops),
                  let decoded = try? JSONDecoder().decode([GtfsStop].self, from: data) else {
                return IdelisDefaults.initialStops
            }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.savedStops)
            }
        }
    }

    var lineIconsMap: [String: String] {
        get { defaults.dictionary(forKey: Keys.lineIconsMap) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Keys.lineIconsMap) }
    }

    // MARK: - JSON Backup Export / Import

    struct BackupPayload: Codable {
        let themeMode: ThemeMode
        let inAppRefreshFrequency: InAppRefreshFrequency
        let widgetRefreshFrequency: WidgetRefreshFrequency
        let gtfsSyncFrequency: GtfsSyncFrequency
        let trafficRefreshFrequency: TrafficRefreshFrequency
        let trafficNotificationsEnabled: Bool
        let favoriteStopIds: [String]
        let recentStopIds: [String]
        let lastSelectedStop: GtfsStop?
        let savedStops: [GtfsStop]
    }

    func exportBackupJSON() -> Data? {
        let payload = BackupPayload(
            themeMode: themeMode,
            inAppRefreshFrequency: inAppRefreshFrequency,
            widgetRefreshFrequency: widgetRefreshFrequency,
            gtfsSyncFrequency: gtfsSyncFrequency,
            trafficRefreshFrequency: trafficRefreshFrequency,
            trafficNotificationsEnabled: trafficNotificationsEnabled,
            favoriteStopIds: Array(favoriteStopIds),
            recentStopIds: recentStopIds,
            lastSelectedStop: lastSelectedStop,
            savedStops: savedStops
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(payload)
    }

    func importBackupJSON(_ data: Data) throws {
        let payload = try JSONDecoder().decode(BackupPayload.self, from: data)
        themeMode = payload.themeMode
        inAppRefreshFrequency = payload.inAppRefreshFrequency
        widgetRefreshFrequency = payload.widgetRefreshFrequency
        gtfsSyncFrequency = payload.gtfsSyncFrequency
        trafficRefreshFrequency = payload.trafficRefreshFrequency
        trafficNotificationsEnabled = payload.trafficNotificationsEnabled
        favoriteStopIds = Set(payload.favoriteStopIds)
        recentStopIds = payload.recentStopIds
        if let stop = payload.lastSelectedStop {
            lastSelectedStop = stop
        }
        if !payload.savedStops.isEmpty {
            savedStops = payload.savedStops
        }
    }
}
