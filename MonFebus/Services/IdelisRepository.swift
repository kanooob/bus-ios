import Foundation
import CoreLocation
import ZIPFoundation

struct DeparturesResult {
    let departures: [DepartureComparison]
    let isOfflineFallback: Bool
    let statusMessage: String
    var isStopNotServed: Bool = false
    var notServedMessage: String?
    var notServedEntries: [NotServedEntry] = []
    var isError: Bool = false
    var errorMessage: String?
}

struct NearestStopResolution {
    let stop: GtfsStop
    let distanceMeters: Double
    let matchedViaWebSearch: Bool
}

@MainActor
final class IdelisRepository {
    static let shared = IdelisRepository()

    private let webScraper = IdelisWebScraperService.shared
    private let exploreService = IdelisExploreService.shared
    private let siriService = IdelisSiriService.shared
    private let prefs = PreferencesManager.shared

    private(set) var cachedRoutes: [OfficialRouteGtfs] = []
    private(set) var cachedStopServings: [StopServing] = []
    private(set) var lineIconsMap: [String: String] = [:]

    private init() {
        self.lineIconsMap = prefs.lineIconsMap
    }

    // MARK: - Line Icons & Routes

    func resolveLineIconUrl(lineRef: String) -> String? {
        let upper = lineRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !upper.isEmpty else { return nil }
        return lineIconsMap[upper] ?? lineIconsMap[upper.replacingOccurrences(of: "LIGNE ", with: "")]
    }

    func syncRoutesAndIcons() async {
        async let iconsTask = try? exploreService.downloadLineIcons()
        async let routesTask = try? exploreService.downloadOfficialRoutesGtfs()
        async let stopsTask = try? exploreService.downloadStopsByLineAndDirection()

        if let icons = await iconsTask, !icons.isEmpty {
            self.lineIconsMap = icons
            prefs.lineIconsMap = icons
        }
        if let routes = await routesTask, !routes.isEmpty {
            self.cachedRoutes = routes
        }
        if let servings = await stopsTask, !servings.isEmpty {
            self.cachedStopServings = servings
            mergeStopsIntoCache(servings)
        }
    }

    private func mergeStopsIntoCache(_ servings: [StopServing]) {
        var existing = prefs.savedStops
        var byName = Dictionary(grouping: existing, by: { $0.stopName.lowercased() })

        for serving in servings where serving.lat != 0 && serving.lon != 0 {
            let key = serving.stopName.lowercased()
            if byName[key] == nil {
                let pole = serving.pole ?? serving.stopName
                let stop = GtfsStop(
                    stopId: "WEB_\(pole.replacingOccurrences(of: " ", with: "_"))",
                    stopName: IdelisDisplayFormatter.formatLocationName(serving.stopName),
                    stopDesc: serving.commune.map { "\($0) • Ligne \(serving.lineRef)" } ?? "Ligne \(serving.lineRef)",
                    stopLat: serving.lat,
                    stopLon: serving.lon,
                    parentStation: pole
                )
                existing.append(stop)
                byName[key] = [stop]
            }
        }
        prefs.savedStops = existing
    }

    // MARK: - Real-time Departures

    func fetchDepartures(for stop: GtfsStop) async -> DeparturesResult {
        let poleName = resolvePoleName(for: stop)

        do {
            let monitoring = try await webScraper.getStopMonitoring(poleName: poleName)
            var comparisons = webScraper.convertToDepartureComparisons(monitoring.departures, poleName: poleName)
            comparisons = comparisons.map { dep in
                var copy = dep
                if copy.iconUrl == nil {
                    copy.iconUrl = resolveLineIconUrl(lineRef: dep.lineRef)
                }
                return copy
            }
            comparisons.sort { $0.minutesUntilDeparture < $1.minutesUntilDeparture }

            if monitoring.isStopNotServed && comparisons.isEmpty {
                return DeparturesResult(
                    departures: [],
                    isOfflineFallback: false,
                    statusMessage: monitoring.notServedMessage ?? "Arrêt non desservi",
                    isStopNotServed: true,
                    notServedMessage: monitoring.notServedMessage,
                    notServedEntries: monitoring.notServedEntries
                )
            }

            let status = comparisons.isEmpty
                ? "Aucun passage imminent trouvé pour \(stop.stopName)"
                : "Temps réel idelis.fr • \(comparisons.count) passage(s)"

            return DeparturesResult(
                departures: comparisons,
                isOfflineFallback: false,
                statusMessage: status,
                isStopNotServed: false,
                notServedMessage: monitoring.notServedMessage,
                notServedEntries: monitoring.notServedEntries
            )
        } catch {
            // Fallback SIRI SOAP si l'endpoint web échoue
            if let siriVisits = try? await siriService.getStopMonitoring(stopId: poleName), !siriVisits.isEmpty {
                let comparisons = convertSiriToComparisons(siriVisits)
                return DeparturesResult(
                    departures: comparisons,
                    isOfflineFallback: false,
                    statusMessage: "Temps réel SIRI • \(comparisons.count) passage(s)"
                )
            }

            return DeparturesResult(
                departures: [],
                isOfflineFallback: true,
                statusMessage: "Connexion impossible : \(error.localizedDescription)",
                isError: true,
                errorMessage: error.localizedDescription
            )
        }
    }

    private func resolvePoleName(for stop: GtfsStop) -> String {
        if let parent = stop.parentStation?.trimmingCharacters(in: .whitespacesAndNewlines), !parent.isEmpty {
            return parent
        }
        if stop.stopId.hasPrefix("WEB_") {
            return String(stop.stopId.dropFirst(4)).replacingOccurrences(of: "_", with: " ")
        }
        return stop.stopName
            .replacingOccurrences(of: "Pôle ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func convertSiriToComparisons(_ visits: [SiriMonitoredStopVisit]) -> [DepartureComparison] {
        let isoFormatter = ISO8601DateFormatter()
        let timeFormatter = DateFormatter()
        timeFormatter.timeZone = TimeZone(identifier: "Europe/Paris")
        timeFormatter.dateFormat = "HH:mm"
        let now = Date()

        return visits.enumerated().map { idx, visit in
            let aimedDate = isoFormatter.date(from: visit.aimedDepartureTime) ?? now
            let expectedDate = isoFormatter.date(from: visit.expectedDepartureTime) ?? aimedDate
            let waitMins = max(0, Int(round(expectedDate.timeIntervalSince(now) / 60.0)))
            let delayMins = Int(round(expectedDate.timeIntervalSince(aimedDate) / 60.0))
            let colorHex = IdelisDefaults.lineColorHex(for: visit.lineRef)
            let textHex = IdelisDefaults.contrastTextHex(for: colorHex)

            let status: DepartureStatus = delayMins > 0 ? .delayed : (delayMins < 0 ? .early : .onTime)
            return DepartureComparison(
                id: "siri_\(visit.lineRef)_\(idx)_\(visit.destinationName)",
                lineRef: visit.lineRef,
                lineName: IdelisDisplayFormatter.formatLineLabel(visit.lineRef),
                destinationName: visit.destinationName,
                routeColorHex: colorHex,
                routeTextColorHex: textHex,
                aimedDepartureTimeFormatted: timeFormatter.string(from: aimedDate),
                expectedDepartureTimeFormatted: timeFormatter.string(from: expectedDate),
                delayMinutes: delayMins,
                status: status,
                isRealTime: true,
                minutesUntilDeparture: waitMins,
                comparisonLabel: "SIRI temps réel",
                iconUrl: resolveLineIconUrl(lineRef: visit.lineRef)
            )
        }
    }

    // MARK: - Stop Search & Nearest Stop

    func searchStops(query: String) async throws -> [IdelisWebStop] {
        try await webScraper.autocompleteStops(searchTerm: query)
    }

    func saveWebStop(_ webStop: IdelisWebStop, lat: Double = 0.0, lon: Double = 0.0) -> GtfsStop {
        let stopId = "WEB_\(webStop.pole.replacingOccurrences(of: " ", with: "_"))"
        var stops = prefs.savedStops
        if let idx = stops.firstIndex(where: { $0.stopId == stopId }) {
            if stops[idx].stopLat == 0 && lat != 0 {
                stops[idx].stopLat = lat
                stops[idx].stopLon = lon
                prefs.savedStops = stops
            }
            return stops[idx]
        }

        let newStop = GtfsStop(
            stopId: stopId,
            stopName: IdelisDisplayFormatter.formatLocationName(webStop.name),
            stopDesc: "Arrêt réseau idelis.fr (Pôle : \(webStop.pole))",
            stopLat: lat,
            stopLon: lon,
            parentStation: webStop.pole
        )
        stops.append(newStop)
        prefs.savedStops = stops
        return newStop
    }

    func resolveNearestStop(userLocation: CLLocation) async -> NearestStopResolution? {
        if cachedStopServings.isEmpty {
            if let servings = try? await exploreService.downloadStopsByLineAndDirection() {
                cachedStopServings = servings
                mergeStopsIntoCache(servings)
            }
        }

        let candidates = prefs.savedStops.filter { $0.stopLat != 0 && $0.stopLon != 0 }
        guard let closest = candidates.min(by: { a, b in
            let locA = CLLocation(latitude: a.stopLat, longitude: a.stopLon)
            let locB = CLLocation(latitude: b.stopLat, longitude: b.stopLon)
            return userLocation.distance(from: locA) < userLocation.distance(from: locB)
        }) else {
            return nil
        }

        let dist = userLocation.distance(from: CLLocation(latitude: closest.stopLat, longitude: closest.stopLon))
        if let webMatches = try? await searchStops(query: closest.stopName), let best = webMatches.first {
            let saved = saveWebStop(best, lat: closest.stopLat, lon: closest.stopLon)
            return NearestStopResolution(stop: saved, distanceMeters: dist, matchedViaWebSearch: true)
        }

        return NearestStopResolution(stop: closest, distanceMeters: dist, matchedViaWebSearch: false)
    }

    // MARK: - Route Stops Detail

    func buildRouteLineDetail(for departure: DepartureComparison, currentStopName: String, selectedDirection: String? = nil) async -> RouteLineDetail {
        if cachedStopServings.isEmpty {
            if let servings = try? await exploreService.downloadStopsByLineAndDirection() {
                cachedStopServings = servings
            }
        }

        let lineUpper = departure.lineRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let lineServings = cachedStopServings.filter { $0.lineRef.uppercased() == lineUpper }
        let directions = Array(Set(lineServings.map { $0.direction }.filter { !$0.isEmpty })).sorted()
        let activeDir = selectedDirection ?? directions.first(where: {
            departure.destinationName.localizedCaseInsensitiveContains($0) || $0.localizedCaseInsensitiveContains(departure.destinationName)
        }) ?? directions.first ?? departure.destinationName

        let dirServings = lineServings.filter { $0.direction == activeDir }
        let uniqueStops = dirServings.reduce(into: [StopServing]()) { acc, item in
            if !acc.contains(where: { $0.stopName.caseInsensitiveCompare(item.stopName) == .orderedSame }) {
                acc.append(item)
            }
        }

        let currentNorm = currentStopName.folding(options: .diacriticInsensitive, locale: .current).lowercased()
        let currentIdx = uniqueStops.firstIndex {
            $0.stopName.folding(options: .diacriticInsensitive, locale: .current).lowercased().contains(currentNorm)
            || currentNorm.contains($0.stopName.folding(options: .diacriticInsensitive, locale: .current).lowercased())
        } ?? -1

        let items: [RouteStopItem] = uniqueStops.enumerated().map { idx, serving in
            let isCurrent = idx == currentIdx
            let isPassed = currentIdx >= 0 && idx < currentIdx
            return RouteStopItem(
                stopName: IdelisDisplayFormatter.formatLocationName(serving.stopName),
                canonicalName: serving.stopName,
                sequenceIndex: idx + 1,
                isTerminus: idx == uniqueStops.count - 1,
                isStart: idx == 0,
                isCurrentStop: isCurrent,
                isPassedBeforeCurrent: isPassed,
                commune: serving.commune
            )
        }

        return RouteLineDetail(
            lineCode: departure.lineRef,
            lineLabel: departure.lineName,
            routeLongName: cachedRoutes.first(where: { $0.lineCode.uppercased() == lineUpper })?.descriptif ?? departure.lineName,
            colorHex: departure.routeColorHex,
            textColorHex: departure.routeTextColorHex,
            iconUrl: departure.iconUrl,
            availableDirections: directions.isEmpty ? [activeDir] : directions,
            selectedDirection: activeDir,
            terminusName: items.last?.stopName ?? departure.destinationName,
            startName: items.first?.stopName ?? "",
            totalStopsCount: items.count,
            stops: items,
            waitMinutes: departure.minutesUntilDeparture,
            aimedTimeFormatted: departure.aimedDepartureTimeFormatted,
            expectedTimeFormatted: departure.expectedDepartureTimeFormatted,
            delayMinutes: departure.delayMinutes,
            departureStatus: departure.status,
            isRealTime: departure.isRealTime,
            stopsRemainingToTerminus: currentIdx >= 0 ? max(0, items.count - 1 - currentIdx) : nil
        )
    }

    // MARK: - Traffic Alerts & Mobility

    func fetchTrafficAlerts() async throws -> [TrafficAlert] {
        let webAlerts = try await webScraper.getInfosTrafic()
        return webAlerts.map { item in
            let pictos = item.affectedLines.compactMap { resolveLineIconUrl(lineRef: $0) }
            return TrafficAlert(
                id: item.id,
                title: item.title,
                messageText: item.description,
                affectedLines: item.affectedLines,
                severity: "WARNING",
                publishedDate: item.publishedDate,
                affectedLinePictos: pictos.isEmpty ? item.affectedLinePictos : pictos,
                deviationLink: item.deviationLink
            )
        }
    }

    func fetchParkAndRides() async throws -> [ParkAndRide] {
        try await exploreService.downloadParkAndRides()
    }

    func fetchIdeCycleStations() async throws -> [IdeCycleStation] {
        try await exploreService.downloadIdeCycleStations()
    }

    func fetchFleetVehicles() async throws -> [BusVehicle] {
        try await exploreService.downloadFleetVehicles()
    }

    // MARK: - GTFS ZIP Sync

    func syncGtfsArchive() async -> GtfsSyncReport {
        let urlStr = prefs.gtfsZipUrl
        guard let url = URL(string: urlStr) else {
            return GtfsSyncReport(success: false, errorMessage: "URL GTFS invalide")
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return GtfsSyncReport(success: false, errorMessage: "HTTP \(http.statusCode)")
            }

            let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("idelis_gtfs.zip")
            try data.write(to: tempZip)

            let archive = try Archive(url: tempZip, accessMode: .read)
            let files = archive.map { $0.path.split(separator: "/").last.map(String.init) ?? $0.path }
                .filter { $0.hasSuffix(".txt") }

            prefs.lastGtfsSyncTimestamp = Date().timeIntervalSince1970
            try? FileManager.default.removeItem(at: tempZip)

            return GtfsSyncReport(
                stopsCount: prefs.savedStops.count,
                routesCount: max(cachedRoutes.count, IdelisDefaults.initialRoutes.count),
                tripsCount: 0,
                stopTimesCount: 0,
                activePeriod: currentDefaultPeriod(),
                downloadedFiles: files,
                success: true,
                sourceUsed: "Direct"
            )
        } catch {
            return GtfsSyncReport(success: false, errorMessage: error.localizedDescription)
        }
    }

    func currentDefaultPeriod() -> IdelisPeriod {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: Date())
        switch weekday {
        case 1: return .verte   // Dimanche
        case 7: return .grise   // Samedi
        default: return .orange // Lundi-Vendredi
        }
    }
}
