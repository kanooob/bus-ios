import Foundation
import SwiftUI

struct WelcomeDownloadState {
    var isRunning = false
    var isCompleted = false
    var hasPartialError = false
    var errorMessage: String?
    var progress: Double = 0
    var currentStepText = "Préparation du réseau Idelis..."
    var routesDone = false
    var stopsDone = false
    var gtfsDone = false
    var departuresDone = false
}

@MainActor
final class TransitBoardViewModel: ObservableObject {
    @Published var showWelcomeScreen: Bool
    @Published var welcomeState = WelcomeDownloadState()

    @Published var selectedStop: GtfsStop
    @Published var departures: [DepartureComparison] = []
    @Published var filteredDepartures: [DepartureComparison] = []
    @Published var availableLines: [String] = []
    @Published var selectedLineFilter: String?

    @Published var allStops: [GtfsStop] = []
    @Published var favoriteStopIds: Set<String> = []
    @Published var recentStopIds: [String] = []
    @Published var searchQuery: String = ""
    @Published var webSuggestions: [IdelisWebStop] = []
    @Published var isWebSearching = false
    @Published var webSearchErrorMessage: String?

    @Published var isLoading = false
    @Published var isDeparturesLoading = false
    @Published var isManualRefreshing = false
    @Published var departuresErrorMessage: String?
    @Published var isTheoreticalFallback = false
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

    @Published var isGtfsSyncing = false
    @Published var gtfsSyncReport: GtfsSyncReport?
    @Published var activePeriod: IdelisPeriod

    // Yearly Recap ("Mes Récaps")
    @Published var currentYear: Int
    @Published var currentYearOpeningsCount: Int = 0
    @Published var currentYearFavoriteLine: RankedLineStat?
    @Published var isDecemberRecapBannerVisible: Bool = false
    @Published var activeRecapPresentation: YearlyRecapPresentation?
    @Published var recapIndexItems: [YearlyRecapIndexItem] = []

    // Preferences mirrored for SwiftUI
    @Published var themeMode: ThemeMode
    @Published var inAppRefreshFrequency: InAppRefreshFrequency
    @Published var gtfsSyncFrequency: GtfsSyncFrequency
    @Published var trafficRefreshFrequency: TrafficRefreshFrequency
    @Published var lastGtfsSyncTimestamp: TimeInterval
    @Published var lastTrafficRefreshTimestamp: TimeInterval
    @Published var webMonitoringUrl: String
    @Published var gtfsZipUrl: String
    @Published var siriSoapUrl: String
    @Published var usageStatsEnabled: Bool

    private let repository = IdelisRepository.shared
    private let prefs = PreferencesManager.shared
    private let recapManager = YearlyRecapManager.shared
    private var tickerTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    init() {
        let showWelcome = !prefs.hasCompletedWelcome
        let initialStop = prefs.lastSelectedStop ?? IdelisDefaults.defaultInitialStop
        self.showWelcomeScreen = showWelcome
        self.selectedStop = initialStop
        self.allStops = prefs.savedStops
        self.favoriteStopIds = prefs.favoriteStopIds
        self.recentStopIds = prefs.recentStopIds
        self.themeMode = prefs.themeMode
        let freq = prefs.inAppRefreshFrequency
        self.inAppRefreshFrequency = freq
        self.secondsUntilRefresh = freq.intervalSeconds
        self.gtfsSyncFrequency = prefs.gtfsSyncFrequency
        self.trafficRefreshFrequency = prefs.trafficRefreshFrequency
        self.lastGtfsSyncTimestamp = prefs.lastGtfsSyncTimestamp
        self.lastTrafficRefreshTimestamp = prefs.lastTrafficRefreshTimestamp
        self.webMonitoringUrl = prefs.webMonitoringUrl
        self.gtfsZipUrl = prefs.gtfsZipUrl
        self.siriSoapUrl = prefs.siriSoapUrl
        self.usageStatsEnabled = prefs.usageStatsEnabled
        self.activePeriod = repository.currentDefaultPeriod()
        self.currentYear = recapManager.currentYear()

        recapManager.recordAppOpen(initialStop: initialStop)
        refreshRecapState()

        if showWelcome {
            Task { await runWelcomeInitialSync() }
        } else {
            Task {
                await repository.syncRoutesAndIcons()
                self.allStops = prefs.savedStops
                if shouldSyncGtfsNow() {
                    let report = await repository.syncGtfsArchive()
                    self.gtfsSyncReport = report
                    self.activePeriod = report.activePeriod
                    self.lastGtfsSyncTimestamp = prefs.lastGtfsSyncTimestamp
                }
                await refreshDepartures()
                await refreshTrafficAlerts()
            }
        }
        startAutoRefreshTicker()
    }

    /// Respecte le réglage de fréquence de synchro GTFS ET l'invalidation par date.
    private func shouldSyncGtfsNow() -> Bool {
        if gtfsSyncFrequency == .never { return false }
        if GtfsScheduleIndex.shared.isStaleForToday { return true }
        let interval = gtfsSyncFrequency.intervalSeconds
        guard interval > 0 else { return false }
        let elapsed = Date().timeIntervalSince1970 - lastGtfsSyncTimestamp
        return lastGtfsSyncTimestamp <= 0 || elapsed >= interval
    }

    // MARK: - Yearly Recap

    func refreshRecapState() {
        let year = recapManager.currentYear()
        self.currentYear = year
        let summary = recapManager.getCurrentYearSummary()
        self.currentYearOpeningsCount = summary.openings
        self.currentYearFavoriteLine = summary.favoriteLine
        self.recapIndexItems = recapManager.getIndexItems()
        let dismissed = prefs.dismissedDecemberRecapYear == year
        self.isDecemberRecapBannerVisible = recapManager.isDecember() && !dismissed
    }

    func openYearlyRecap(_ year: Int) {
        // Comme sur Android : dès l'ouverture du Wrapped, masquer le bandeau d'accueil pour l'année en cours
        if year == currentYear {
            prefs.dismissedDecemberRecapYear = year
            withAnimation(.easeInOut(duration: 0.2)) {
                isDecemberRecapBannerVisible = false
            }
        }
        self.activeRecapPresentation = recapManager.buildPresentation(for: year)
    }

    func dismissDecemberRecapBanner() {
        prefs.dismissedDecemberRecapYear = currentYear
        withAnimation(.easeInOut(duration: 0.2)) {
            isDecemberRecapBannerVisible = false
        }
    }

    // MARK: - Welcome Onboarding

    func runWelcomeInitialSync() async {
        welcomeState = WelcomeDownloadState(
            isRunning: true,
            progress: 0.15,
            currentStepText: "Téléchargement des lignes & icônes officielles..."
        )
        await repository.syncRoutesAndIcons()
        welcomeState.routesDone = true
        welcomeState.stopsDone = true
        welcomeState.progress = 0.55
        welcomeState.currentStepText = "Horaires complets (GTFS)..."
        let gtfsReport = await repository.syncGtfsArchive()
        self.gtfsSyncReport = gtfsReport
        self.activePeriod = gtfsReport.activePeriod
        welcomeState.gtfsDone = true
        welcomeState.progress = 0.78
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
            await refreshTrafficAlerts()
        }
    }

    func handleAppBecameActive() {
        isAutoRefreshPaused = false
        UsageStatsPingService.shared.sendPingInBackground()
        guard !showWelcomeScreen else { return }
        refreshRecapState()
        Task {
            if shouldSyncGtfsNow() {
                let report = await repository.syncGtfsArchive()
                self.gtfsSyncReport = report
                self.activePeriod = report.activePeriod
                self.lastGtfsSyncTimestamp = prefs.lastGtfsSyncTimestamp
            }
            await refreshDepartures(isManual: false)
        }
    }

    func retryWelcomeDownload() {
        Task { await runWelcomeInitialSync() }
    }

    func dismissDeparturesError() {
        withAnimation(.easeOut(duration: 0.2)) {
            departuresErrorMessage = nil
        }
    }

    // MARK: - Departures & Auto-Refresh

    func refreshDepartures(isManual: Bool = false) async {
        if departures.isEmpty {
            isLoading = true
        }
        if isManual {
            isManualRefreshing = true
        }
        isDeparturesLoading = true

        let result = await repository.fetchDepartures(for: selectedStop)

        if result.isError && !departures.isEmpty {
            // Conserver les horaires précédents en cas d'erreur de rafraîchissement (comme sur Android)
            self.departuresErrorMessage = result.errorMessage
            self.isDeparturesLoading = false
            self.isManualRefreshing = false
            self.isLoading = false
            return
        }

        departuresErrorMessage = nil

        // Normalement UNIQUEMENT temps réel ; horaires théoriques uniquement si idelis ne répond pas / timeout
        let displayed = result.isTheoreticalFallback
            ? result.departures
            : result.departures.filter { $0.isRealTime }
        self.departures = displayed
        self.isTheoreticalFallback = result.isTheoreticalFallback
        self.availableLines = Array(Set(displayed.map { $0.lineRef })).sorted()
        applyLineFilter()

        self.isStopNotServed = result.isStopNotServed
        self.notServedMessage = result.notServedMessage
        self.notServedEntries = result.notServedEntries
        self.statusMessage = result.statusMessage
        if result.isError {
            self.departuresErrorMessage = result.errorMessage
        }

        recapManager.recordDeparturesObserved(stop: selectedStop, departures: displayed.filter { $0.isRealTime })
        refreshRecapState()

        // Rafraîchir l'attente et l'état du passage ouvert dans « Plus d'infos sur le bus »
        if let activeDep = selectedDepartureForRouteDetail, var detail = selectedRouteDetail {
            let activeAliases = IdelisDefaults.lineCodeAliases(for: activeDep.lineRef)
            let activeDest = IdelisDisplayFormatter.formatDestinationParts(activeDep.destinationName).destination.lowercased()
            if let matched = displayed.first(where: { dep in
                let sameLine = !IdelisDefaults.lineCodeAliases(for: dep.lineRef).isDisjoint(with: activeAliases)
                let sameDest = IdelisDisplayFormatter.formatDestinationParts(dep.destinationName).destination.lowercased() == activeDest
                let sameVehicle = (activeDep.vehicleRef != nil && dep.vehicleRef == activeDep.vehicleRef)
                return sameLine && (sameVehicle || sameDest)
            }) {
                detail.waitMinutes = matched.minutesUntilDeparture
                detail.aimedTimeFormatted = matched.aimedDepartureTimeFormatted
                detail.expectedTimeFormatted = matched.expectedDepartureTimeFormatted
                detail.delayMinutes = matched.delayMinutes
                detail.departureStatus = matched.status
                detail.isRealTime = matched.isRealTime
                detail.isDelayIndeterminate = matched.isDelayIndeterminate
                detail.rawDelayMinutes = matched.rawDelayMinutes
                if let vr = matched.vehicleRef, !vr.isEmpty {
                    detail.vehicleRef = vr
                }
                self.selectedRouteDetail = detail
            }
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        self.lastUpdatedFormatted = formatter.string(from: Date())
        self.secondsUntilRefresh = inAppRefreshFrequency.intervalSeconds
        self.isDeparturesLoading = false
        self.isManualRefreshing = false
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
        recapManager.recordStopVisit(stop)
        refreshRecapState()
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
        IdelisHaptics.selection()
    }

    func toggleFavoriteWebStop(_ webStop: IdelisWebStop) {
        let saved = repository.saveWebStop(webStop)
        allStops = prefs.savedStops
        toggleFavorite(stopId: saved.stopId)
    }

    func selectStopFromRouteDetail(_ stopName: String) {
        let stop = repository.resolveStop(byName: stopName)
        allStops = prefs.savedStops
        closeRouteDetail()
        selectStop(stop)
        IdelisHaptics.lightImpact()
    }

    func clearNearestStopError() {
        nearestStopErrorMessage = nil
    }

    func updatePickerSearchQuery(_ query: String) {
        searchQuery = query
        searchWebStops(query: query)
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

    // MARK: - Traffic Alerts

    func refreshTrafficAlerts(markReadOnSuccess: Bool = false) async {
        isTrafficLoading = true
        trafficErrorMessage = nil
        async let periodTask = repository.fetchCurrentPeriod()
        do {
            let alerts = try await repository.fetchTrafficAlerts()
            self.trafficAlerts = alerts
            self.activePeriod = await periodTask
            let nowTs = Date().timeIntervalSince1970
            prefs.lastTrafficRefreshTimestamp = nowTs
            self.lastTrafficRefreshTimestamp = nowTs
            if markReadOnSuccess {
                markTrafficAlertsAsRead()
            } else {
                let seen = prefs.seenTrafficAlertIds
                self.unreadTrafficAlertCount = alerts.filter { !seen.contains($0.id) }.count
            }
        } catch {
            self.activePeriod = await periodTask
            self.trafficErrorMessage = error.localizedDescription
        }
        isTrafficLoading = false
    }

    func markTrafficAlertsAsRead() {
        let allIds = Set(trafficAlerts.map { $0.id })
        prefs.seenTrafficAlertIds = prefs.seenTrafficAlertIds.union(allIds)
        unreadTrafficAlertCount = 0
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

    func updateGtfsSyncFrequency(_ freq: GtfsSyncFrequency) {
        gtfsSyncFrequency = freq
        prefs.gtfsSyncFrequency = freq
    }

    func updateTrafficRefreshFrequency(_ freq: TrafficRefreshFrequency) {
        trafficRefreshFrequency = freq
        prefs.trafficRefreshFrequency = freq
    }

    func updateUsageStatsEnabled(_ enabled: Bool) {
        usageStatsEnabled = enabled
        prefs.usageStatsEnabled = enabled
    }

    func syncGtfsNow() async {
        isGtfsSyncing = true
        let report = await repository.syncGtfsArchive()
        self.gtfsSyncReport = report
        self.activePeriod = report.activePeriod
        self.lastGtfsSyncTimestamp = prefs.lastGtfsSyncTimestamp
        self.isGtfsSyncing = false
    }

    func saveAdvancedSettings(webUrl: String, gtfsUrl: String, siriUrl: String) {
        let w = webUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let g = gtfsUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = siriUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !w.isEmpty {
            prefs.webMonitoringUrl = w
            webMonitoringUrl = w
        }
        if !g.isEmpty {
            prefs.gtfsZipUrl = g
            gtfsZipUrl = g
        }
        if !s.isEmpty {
            prefs.siriSoapUrl = s
            siriSoapUrl = s
        }
    }

    func resetAdvancedUrlsToDefault() {
        prefs.resetAdvancedUrls()
        webMonitoringUrl = prefs.webMonitoringUrl
        gtfsZipUrl = prefs.gtfsZipUrl
        siriSoapUrl = prefs.siriSoapUrl
    }
}
