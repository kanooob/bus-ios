import Foundation

final class PreferencesManager {
    static let shared = PreferencesManager()

    static let defaultWebUrl = "https://www.idelis.fr/?type=777"
    static let defaultGtfsZipUrl = "https://data.idelis.fr/api/explore/v2.1/catalog/datasets/fichier-des-donnees-theoriques-du-reseau-idelis-au-format-gtfs/exports/json/?lang=fr&timezone=Europe%2FParis"
    static let defaultSiriUrl = "https://api.idelis.fr/siri.svc"

    private let defaults: UserDefaults

    private enum Keys {
        static let hasCompletedWelcome = "has_completed_welcome"
        static let lastSelectedStop = "last_selected_stop_snapshot"
        static let favoriteStopIds = "favorite_stop_ids"
        static let recentStopIds = "recent_stop_ids"
        static let savedStops = "saved_stops_cache"
        static let themeMode = "theme_mode"
        static let inAppRefresh = "in_app_refresh_frequency"
        static let gtfsSyncFrequency = "gtfs_sync_frequency"
        static let trafficRefreshFrequency = "traffic_refresh_frequency"
        static let lastGtfsSyncTimestamp = "last_gtfs_sync_timestamp"
        static let lastTrafficRefreshTimestamp = "last_traffic_refresh_timestamp"
        static let seenTrafficAlertIds = "seen_traffic_alert_ids"
        static let webMonitoringUrl = "web_monitoring_url"
        static let gtfsZipUrl = "gtfs_zip_url"
        static let siriSoapUrl = "siri_soap_url"
        static let lineIconsMap = "line_icons_map"
        static let dismissedDecemberRecapYear = "dismissed_december_recap_year"
        static let usageStatsEnabled = "usage_stats_enabled"
        static let lastUsageStatsPingDate = "last_usage_stats_ping_date"
    }

    init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults
        migrateLegacyGtfsUrlIfNeeded()
    }

    /// Migre les anciennes URLs GTFS connues (alternative_exports, opendata.idelis.fr) vers l'export JSON OpenDataSoft par défaut.
    private func migrateLegacyGtfsUrlIfNeeded() {
        guard let stored = defaults.string(forKey: Keys.gtfsZipUrl)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return
        }
        let lower = stored.lowercased()
        let isLegacy = stored.isEmpty
            || lower.contains("alternative_exports/https_opendata_idelis_fr")
            || lower.contains("opendata.idelis.fr/?file=gtfs_multiroutes")
        if isLegacy {
            defaults.set(Self.defaultGtfsZipUrl, forKey: Keys.gtfsZipUrl)
        }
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

    func resetAdvancedUrls() {
        webMonitoringUrl = Self.defaultWebUrl
        gtfsZipUrl = Self.defaultGtfsZipUrl
        siriSoapUrl = Self.defaultSiriUrl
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

    var dismissedDecemberRecapYear: Int {
        get { defaults.integer(forKey: Keys.dismissedDecemberRecapYear) }
        set { defaults.set(newValue, forKey: Keys.dismissedDecemberRecapYear) }
    }

    var usageStatsEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.usageStatsEnabled) == nil { return true }
            return defaults.bool(forKey: Keys.usageStatsEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.usageStatsEnabled) }
    }

    var lastUsageStatsPingDate: String? {
        get { defaults.string(forKey: Keys.lastUsageStatsPingDate) }
        set { defaults.set(newValue, forKey: Keys.lastUsageStatsPingDate) }
    }

    // MARK: - JSON Backup Export / Import (schéma versionné et décodage tolérant)

    static let backupSchemaVersion = 2

    struct BackupPayload: Codable {
        let schemaVersion: Int
        let themeMode: ThemeMode
        let inAppRefreshFrequency: InAppRefreshFrequency
        let gtfsSyncFrequency: GtfsSyncFrequency
        let trafficRefreshFrequency: TrafficRefreshFrequency
        let favoriteStopIds: [String]
        let recentStopIds: [String]
        let lastSelectedStop: GtfsStop?
        let savedStops: [GtfsStop]
        let usageStatsEnabled: Bool
        let yearlyRecapSnapshots: [YearlyRecapSnapshot]

        init(
            schemaVersion: Int = PreferencesManager.backupSchemaVersion,
            themeMode: ThemeMode,
            inAppRefreshFrequency: InAppRefreshFrequency,
            gtfsSyncFrequency: GtfsSyncFrequency,
            trafficRefreshFrequency: TrafficRefreshFrequency,
            favoriteStopIds: [String],
            recentStopIds: [String],
            lastSelectedStop: GtfsStop?,
            savedStops: [GtfsStop],
            usageStatsEnabled: Bool,
            yearlyRecapSnapshots: [YearlyRecapSnapshot]
        ) {
            self.schemaVersion = schemaVersion
            self.themeMode = themeMode
            self.inAppRefreshFrequency = inAppRefreshFrequency
            self.gtfsSyncFrequency = gtfsSyncFrequency
            self.trafficRefreshFrequency = trafficRefreshFrequency
            self.favoriteStopIds = favoriteStopIds
            self.recentStopIds = recentStopIds
            self.lastSelectedStop = lastSelectedStop
            self.savedStops = savedStops
            self.usageStatsEnabled = usageStatsEnabled
            self.yearlyRecapSnapshots = yearlyRecapSnapshots
        }

        enum CodingKeys: String, CodingKey {
            case schemaVersion
            case themeMode
            case inAppRefreshFrequency
            case gtfsSyncFrequency
            case trafficRefreshFrequency
            case favoriteStopIds
            case recentStopIds
            case lastSelectedStop
            case savedStops
            case usageStatsEnabled
            case yearlyRecapSnapshots
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.schemaVersion = (try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
            self.themeMode = (try? container.decodeIfPresent(ThemeMode.self, forKey: .themeMode)) ?? .system
            self.inAppRefreshFrequency = (try? container.decodeIfPresent(InAppRefreshFrequency.self, forKey: .inAppRefreshFrequency)) ?? .every1Min
            self.gtfsSyncFrequency = (try? container.decodeIfPresent(GtfsSyncFrequency.self, forKey: .gtfsSyncFrequency)) ?? .dailyOnOpen
            self.trafficRefreshFrequency = (try? container.decodeIfPresent(TrafficRefreshFrequency.self, forKey: .trafficRefreshFrequency)) ?? .every2Hours
            self.favoriteStopIds = (try? container.decodeIfPresent([String].self, forKey: .favoriteStopIds)) ?? []
            self.recentStopIds = (try? container.decodeIfPresent([String].self, forKey: .recentStopIds)) ?? []
            self.lastSelectedStop = try? container.decodeIfPresent(GtfsStop.self, forKey: .lastSelectedStop)
            self.savedStops = (try? container.decodeIfPresent([GtfsStop].self, forKey: .savedStops)) ?? []
            self.usageStatsEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .usageStatsEnabled)) ?? true
            self.yearlyRecapSnapshots = (try? container.decodeIfPresent([YearlyRecapSnapshot].self, forKey: .yearlyRecapSnapshots)) ?? []
        }
    }

    func exportBackupJSON() -> Data? {
        let payload = BackupPayload(
            themeMode: themeMode,
            inAppRefreshFrequency: inAppRefreshFrequency,
            gtfsSyncFrequency: gtfsSyncFrequency,
            trafficRefreshFrequency: trafficRefreshFrequency,
            favoriteStopIds: Array(favoriteStopIds),
            recentStopIds: recentStopIds,
            lastSelectedStop: lastSelectedStop,
            savedStops: savedStops,
            usageStatsEnabled: usageStatsEnabled,
            yearlyRecapSnapshots: YearlyRecapManager.shared.exportCompactedSnapshots()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(payload)
    }

    func importBackupJSON(_ data: Data) throws {
        let payload = try JSONDecoder().decode(BackupPayload.self, from: data)
        themeMode = payload.themeMode
        inAppRefreshFrequency = payload.inAppRefreshFrequency
        gtfsSyncFrequency = payload.gtfsSyncFrequency
        trafficRefreshFrequency = payload.trafficRefreshFrequency
        favoriteStopIds = Set(payload.favoriteStopIds)
        recentStopIds = payload.recentStopIds
        usageStatsEnabled = payload.usageStatsEnabled
        if let stop = payload.lastSelectedStop {
            lastSelectedStop = stop
        }
        if !payload.savedStops.isEmpty {
            savedStops = payload.savedStops
        }
        if !payload.yearlyRecapSnapshots.isEmpty {
            YearlyRecapManager.shared.mergeCompactedSnapshots(payload.yearlyRecapSnapshots)
        }
    }
}
