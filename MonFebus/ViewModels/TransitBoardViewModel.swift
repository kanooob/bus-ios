import Foundation
import SwiftUI
import WidgetKit

enum AppTab: String, CaseIterable, Identifiable {
    case departures = "Départs"
    case fleet = "Véhicules"
    case alerts = "Trafic"
    case mobility = "P+R & Vélos"

    var id: String { rawValue }
    var iconName: String {
        switch self {
        case .departures: return "bus.fill"
        case .fleet: return "car.2.fill"
        case .alerts: return "exclamationmark.triangle.fill"
        case .mobility: return "bicycle"
        }
    }
}

struct WelcomeDownloadState {
    var isRunning = false
    var isCompleted = false
    var hasPartialError = false
    var errorMessage: String?
    var progress: Double = 0
    var currentStepText = "Préparation du réseau Idelis..."
    var routesDone = false
    var stopsDone = false
    var departuresDone = false
}

@MainActor
final class TransitBoardViewModel: ObservableObject {
    @Published var showWelcomeScreen: Bool
    @Published var welcomeState = WelcomeDownloadState()

    @Published var currentTab: AppTab = .departures
    @Published var selectedStop: GtfsStop
    @Published var departures: [DepartureComparison] = []
    @Published var filteredDepartures: [DepartureComparison] = []
    @Published var availableLines: [String] = []
    @Published var selectedLineFilter: String?

    @Published var allStops: [GtfsStop] = []
    @Published var favoriteStopIds: Set<String> = []
    @Published var recentStopIds: [String] = []
    @Published var webSuggestions: [IdelisWebStop] = []
    @Published var isWebSearching = false
    @Published var webSearchErrorMessage: String?

    @Published var isLoading = false
    @Published var isDeparturesLoading = false
    @Published var departuresErrorMessage: String?
    @Published var statusMessage = ""
    @Published var lastUpdatedFormatted = ""
    @Published var secondsUntilRefresh: Int
    @Published var isAutoRefreshPaused = false

    @Published var isStopNotServed = false
    @Published var notServedMessage: String?
    @Published var notServedEntries: [NotServedEntry] = []

    @Published var isLocatingNearest = false
    @Published var nearestStopErrorMessage: String?

    @Published var selectedDepartureForRouteDetail: DepartureComparison?
    @Published var selectedRouteDetail: RouteLineDetail?

    @Published var trafficAlerts: [TrafficAlert] = []
    @Published var unreadTrafficAlertCount = 0
    @Published var isTrafficLoading = false
    @Published var trafficErrorMessage: String?

    @Published var parkAndRides: [ParkAndRide] = []
    @Published var ideCycleStations: [IdeCycleStation] = []
    @Published var fleetVehicles: [BusVehicle] = []
    @Published var isMobilityLoading = false

    @Published var isGtfsSyncing = false
    @Published var gtfsSyncReport: GtfsSyncReport?
    @Published var activePeriod: IdelisPeriod

    // Preferences mirrored for SwiftUI
    @Published var themeMode: ThemeMode
    @Published var inAppRefreshFrequency: InAppRefreshFrequency
    @Published var widgetRefreshFrequency: WidgetRefreshFrequency
    @Published var gtfsSyncFrequency: GtfsSyncFrequency
    @Published var trafficRefreshFrequency: TrafficRefreshFrequency
    @Published var trafficNotificationsEnabled: Bool

    private let repository = IdelisRepository.shared
    private let prefs = PreferencesManager.shared
    private var tickerTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    init() {
        let showWelcome = !prefs.hasCompletedWelcome
        self.showWelcomeScreen = showWelcome
        self.selectedStop = prefs.lastSelectedStop ?? IdelisDefaults.defaultInitialStop
        self.allStops = prefs.savedStops
        self.favoriteStopIds = prefs.favoriteStopIds
        self.recentStopIds = prefs.recentStopIds
        self.themeMode = prefs.themeMode
        let freq = prefs.inAppRefreshFrequency
        self.inAppRefreshFrequency = freq
        self.secondsUntilRefresh = freq.intervalSeconds
        self.widgetRefreshFrequency = prefs.widgetRefreshFrequency
        self.gtfsSyncFrequency = prefs.gtfsSyncFrequency
        self.trafficRefreshFrequency = prefs.trafficRefreshFrequency
        self.trafficNotificationsEnabled = prefs.trafficNotificationsEnabled
        self.activePeriod = repository.currentDefaultPeriod()

        if showWelcome {
            Task { await runWelcomeInitialSync() }
        } else {
            Task {
                await repository.syncRoutesAndIcons()
                self.allStops = prefs.savedStops
                await refreshDepartures()
                await refreshTrafficAlerts(notifyIfNew: false)
            }
        }
        startAutoRefreshTicker()
    }

    // MARK: - Welcome Onboarding

    func runWelcomeInitialSync() async {
        welcomeState = WelcomeDownloadState(isRunning: true, progress: 0.15, currentStepText: "Téléchargement des lignes & icônes officielles...")
        await repository.syncRoutesAndIcons()
        welcomeState.routesDone = true
        welcomeState.stopsDone = true
        welcomeState.progress = 0.65
        welcomeState.currentStepText = "Chargement des prochains passages en direct..."

        self.allStops = prefs.savedStops
        await refreshDepartures()
        welcomeState.departuresDone = true
        welcomeState.progress = 1.0
        welcomeState.isRunning = false
        welcomeState.isCompleted = true
        welcomeState.currentStepText = "Tout est prêt !"
    }

    func completeWelcomeScreen() {
        prefs.hasCompletedWelcome = true
        showWelcomeScreen = false
        Task {
            await refreshDepartures()
            await refreshTrafficAlerts(notifyIfNew: false)
        }
    }

    // MARK: - Departures & Auto-Refresh

    func refreshDepartures() async {
        isDeparturesLoading = true
        departuresErrorMessage = nil

        let result = await repository.fetchDepartures(for: selectedStop)
        self.departures = result.departures
        self.availableLines = Array(Set(result.departures.map { $0.lineRef })).sorted()
        applyLineFilter()

        self.isStopNotServed = result.isStopNotServed
        self.notServedMessage = result.notServedMessage
        self.notServedEntries = result.notServedEntries
        self.statusMessage = result.statusMessage
        if result.isError {
            self.departuresErrorMessage = result.errorMessage
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        self.lastUpdatedFormatted = formatter.string(from: Date())
        self.secondsUntilRefresh = inAppRefreshFrequency.intervalSeconds
        self.isDeparturesLoading = false
        self.isLoading = false
    }

    func selectLineFilter(_ lineRef: String?) {
        selectedLineFilter = (selectedLineFilter == lineRef) ? nil : lineRef
        applyLineFilter()
    }

    private func applyLineFilter() {
        if let filter = selectedLineFilter {
            filteredDepartures = departures.filter { $0.lineRef.caseInsensitiveCompare(filter) == .orderedSame }
        } else {
            filteredDepartures = departures
        }
    }

    private func startAutoRefreshTicker() {
        tickerTask?.cancel()
        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !self.showWelcomeScreen, !self.isAutoRefreshPaused else { continue }
                let interval = self.inAppRefreshFrequency.intervalSeconds
                guard interval > 0 else { continue }
                if self.secondsUntilRefresh > 1 {
                    self.secondsUntilRefresh -= 1
                } else {
                    self.secondsUntilRefresh = interval
                    await self.refreshDepartures()
                }
            }
        }
    }

    // MARK: - Stop Selection, Favorites, Geolocation

    func selectStop(_ stop: GtfsStop) {
        selectedStop = stop
        selectedLineFilter = nil
        prefs.lastSelectedStop = stop
        addRecentStop(stop.stopId)
        Task { await refreshDepartures() }
    }

    func selectWebStop(_ webStop: IdelisWebStop) {
        let saved = repository.saveWebStop(webStop)
        allStops = prefs.savedStops
        selectStop(saved)
    }

    func toggleFavorite(stopId: String) {
        if favoriteStopIds.contains(stopId) {
            favoriteStopIds.remove(stopId)
        } else {
            favoriteStopIds.insert(stopId)
        }
        prefs.favoriteStopIds = favoriteStopIds
    }

    private func addRecentStop(_ stopId: String) {
        var recents = recentStopIds.filter { $0 != stopId }
        recents.insert(stopId, at: 0)
        recentStopIds = Array(recents.prefix(10))
        prefs.recentStopIds = recentStopIds
    }

    func searchWebStops(query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            webSuggestions = []
            webSearchErrorMessage = nil
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            isWebSearching = true
            webSearchErrorMessage = nil
            do {
                let results = try await repository.searchStops(query: trimmed)
                if !Task.isCancelled {
                    webSuggestions = results
                }
            } catch {
                if !Task.isCancelled {
                    webSearchErrorMessage = error.localizedDescription
                }
            }
            isWebSearching = false
        }
    }

    func selectNearestStop() async {
        isLocatingNearest = true
        nearestStopErrorMessage = nil
        guard let location = await LocationManager.shared.requestSingleLocation() else {
            nearestStopErrorMessage = "Position indisponible. Vérifiez les autorisations de localisation."
            isLocatingNearest = false
            return
        }
        if let resolution = await repository.resolveNearestStop(userLocation: location) {
            allStops = prefs.savedStops
            selectStop(resolution.stop)
        } else {
            nearestStopErrorMessage = "Aucun arrêt géolocalisé trouvé à proximité."
        }
        isLocatingNearest = false
    }

    // MARK: - Route Detail Modal

    func openRouteDetail(for departure: DepartureComparison) {
        selectedDepartureForRouteDetail = departure
        Task {
            let detail = await repository.buildRouteLineDetail(for: departure, currentStopName: selectedStop.stopName)
            self.selectedRouteDetail = detail
        }
    }

    func switchRouteDirection(_ direction: String) {
        guard let dep = selectedDepartureForRouteDetail else { return }
        Task {
            let detail = await repository.buildRouteLineDetail(for: dep, currentStopName: selectedStop.stopName, selectedDirection: direction)
            self.selectedRouteDetail = detail
        }
    }

    func closeRouteDetail() {
        selectedDepartureForRouteDetail = nil
        selectedRouteDetail = nil
    }

    // MARK: - Traffic Alerts & Mobility

    func refreshTrafficAlerts(notifyIfNew: Bool) async {
        isTrafficLoading = true
        trafficErrorMessage = nil
        do {
            let alerts = try await repository.fetchTrafficAlerts()
            self.trafficAlerts = alerts
            let seen = prefs.seenTrafficAlertIds
            let newAlerts = alerts.filter { !seen.contains($0.id) }
            self.unreadTrafficAlertCount = newAlerts.count

            if notifyIfNew && trafficNotificationsEnabled, let firstNew = newAlerts.first {
                NotificationManager.shared.notifyTrafficAlert(firstNew)
            }
            prefs.lastTrafficRefreshTimestamp = Date().timeIntervalSince1970
        } catch {
            self.trafficErrorMessage = error.localizedDescription
        }
        isTrafficLoading = false
    }

    func markTrafficAlertsAsRead() {
        let allIds = Set(trafficAlerts.map { $0.id })
        prefs.seenTrafficAlertIds = prefs.seenTrafficAlertIds.union(allIds)
        unreadTrafficAlertCount = 0
    }

    func loadMobilityData() async {
        isMobilityLoading = true
        async let prTask = try? repository.fetchParkAndRides()
        async let bikeTask = try? repository.fetchIdeCycleStations()
        async let fleetTask = try? repository.fetchFleetVehicles()

        if let pr = await prTask { self.parkAndRides = pr }
        if let bikes = await bikeTask { self.ideCycleStations = bikes }
        if let fleet = await fleetTask { self.fleetVehicles = fleet }
        isMobilityLoading = false
    }

    // MARK: - Settings & GTFS Sync

    func updateThemeMode(_ mode: ThemeMode) {
        themeMode = mode
        prefs.themeMode = mode
    }

    func updateInAppRefresh(_ freq: InAppRefreshFrequency) {
        inAppRefreshFrequency = freq
        prefs.inAppRefreshFrequency = freq
        secondsUntilRefresh = freq.intervalSeconds
    }

    func updateWidgetRefresh(_ freq: WidgetRefreshFrequency) {
        widgetRefreshFrequency = freq
        prefs.widgetRefreshFrequency = freq
        WidgetCenter.shared.reloadAllTimelines()
    }

    func setWidgetStop(_ stop: GtfsStop, useNearest: Bool = false) {
        prefs.widgetSelectedStop = stop
        prefs.widgetUseNearestStop = useNearest
        WidgetCenter.shared.reloadAllTimelines()
    }

    func syncGtfsNow() async {
        isGtfsSyncing = true
        let report = await repository.syncGtfsArchive()
        self.gtfsSyncReport = report
        self.activePeriod = report.activePeriod
        self.isGtfsSyncing = false
    }
}
