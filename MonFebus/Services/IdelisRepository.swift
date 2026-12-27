import Foundation
import CoreLocation

struct DeparturesResult {
    let departures: [DepartureComparison]
    let isOfflineFallback: Bool
    let statusMessage: String
    var isStopNotServed: Bool = false
    var notServedMessage: String?
    var notServedEntries: [NotServedEntry] = []
    var isError: Bool = false
    var errorMessage: String?
    var isTheoreticalFallback: Bool = false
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

    static func makeWebStopId(forPole pole: String) -> String {
        let trimmed = pole.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitized = trimmed.replacingOccurrences(of: #"[^a-zA-Z0-9]"#, with: "_", options: .regularExpression)
        return "WEB_\(sanitized)"
    }

    // MARK: - Line Icons & Routes

    func resolveLineIconUrl(lineRef: String) -> String? {
        let upper = lineRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !upper.isEmpty else { return nil }
        if IdelisDefaults.isOvaligneLineCode(upper) {
            return nil // Utilise toujours l'image embarquée OvaligneIcon
        }
        if IdelisDefaults.isCoxitisLineCode(upper) {
            return IdelisDefaults.coxiOfficialIconUrl
        }
        guard !lineIconsMap.isEmpty else { return nil }

        let clean = IdelisDefaults.stripLinePrefix(upper)
        var candidates: [String] = [upper]
        if !clean.isEmpty && clean != upper { candidates.append(clean) }
        if !clean.isEmpty && clean.allSatisfy({ $0.isNumber }) {
            let stripped = clean.drop(while: { $0 == "0" })
            let normalized = stripped.isEmpty ? "0" : String(stripped)
            if !candidates.contains(normalized) { candidates.append(normalized) }
        }
        if IdelisDefaults.isFebusLineCode(clean) {
            candidates.append(contentsOf: ["F", "FÉBUS", "FEBUS"])
        }
        for key in candidates {
            if let found = lineIconsMap[key], !found.isEmpty {
                return found
            }
        }
        return nil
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
                    stopId: Self.makeWebStopId(forPole: pole),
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
            let allComparisons = webScraper.convertToDepartureComparisons(monitoring.departures, poleName: poleName)

            // Afficher UNIQUEMENT les bus en temps réel (enrichis du retard calculé via GTFS théorique)
            let liveOnly = allComparisons.filter { $0.isRealTime }.map { dep in
                enrichWithGtfsDelay(dep, stopName: stop.stopName)
            }

            if monitoring.isStopNotServed && liveOnly.isEmpty {
                return DeparturesResult(
                    departures: [],
                    isOfflineFallback: false,
                    statusMessage: monitoring.notServedMessage ?? "Arrêt non desservi",
                    isStopNotServed: true,
                    notServedMessage: monitoring.notServedMessage,
                    notServedEntries: monitoring.notServedEntries,
                    isTheoreticalFallback: false
                )
            }

            let status = liveOnly.isEmpty
                ? "Aucun passage en direct actuellement pour \(stop.stopName)"
                : "Temps réel idelis.fr • \(liveOnly.count) passage(s)"

            return DeparturesResult(
                departures: liveOnly,
                isOfflineFallback: false,
                statusMessage: status,
                isStopNotServed: false,
                notServedMessage: monitoring.notServedMessage,
                notServedEntries: monitoring.notServedEntries,
                isTheoreticalFallback: false
            )
        } catch {
            // 1. Fallback SIRI SOAP (uniquement temps réel + calcul retard GTFS)
            if let siriVisits = try? await siriService.getStopMonitoring(stopId: poleName), !siriVisits.isEmpty {
                let comparisons = convertSiriToComparisons(siriVisits)
                    .filter { $0.isRealTime }
                    .map { enrichWithGtfsDelay($0, stopName: stop.stopName) }
                if !comparisons.isEmpty {
                    return DeparturesResult(
                        departures: comparisons,
                        isOfflineFallback: false,
                        statusMessage: "Temps réel SIRI • \(comparisons.count) passage(s)",
                        isTheoreticalFallback: false
                    )
                }
            }

            // 2. Fallback théorique (GTFS) UNIQUEMENT car idelis ne répond pas ou met trop de temps
            let isTimeout = (error as? URLError)?.code == .timedOut
            let reason = isTimeout
                ? "Idelis met trop de temps à répondre. Horaires théoriques (GTFS) affichés."
                : "Idelis ne répond pas actuellement. Horaires théoriques (GTFS) affichés."

            let theoretical = GtfsScheduleIndex.shared.upcomingTheoreticalDepartures(
                for: stop,
                iconUrlResolver: { [weak self] lineRef in
                    self?.resolveLineIconUrl(lineRef: lineRef)
                }
            )
            if !theoretical.isEmpty {
                return DeparturesResult(
                    departures: theoretical,
                    isOfflineFallback: true,
                    statusMessage: reason,
                    isError: false,
                    errorMessage: nil,
                    isTheoreticalFallback: true
                )
            }

            return DeparturesResult(
                departures: [],
                isOfflineFallback: true,
                statusMessage: "Connexion impossible : \(error.localizedDescription)",
                isError: true,
                errorMessage: isTimeout
                    ? "Idelis met trop de temps à répondre et aucun horaire GTFS n'est en cache."
                    : "Idelis ne répond pas : \(error.localizedDescription)",
                isTheoreticalFallback: false
            )
        }
    }

    private func enrichWithGtfsDelay(_ dep: DepartureComparison, stopName: String) -> DepartureComparison {
        var iconUrl = dep.iconUrl
        if iconUrl == nil {
            iconUrl = resolveLineIconUrl(lineRef: dep.lineRef)
        }

        // Ne jamais écraser un aimed SIRI fiable par un match GTFS absent ou douteux
        let hasReliableSiriAimed = dep.hasRealGtfsMatch && !dep.isDelayIndeterminate && dep.comparisonLabel.localizedCaseInsensitiveContains("SIRI")

        let expectedClock = dep.expectedDepartureTimeFormatted ?? dep.aimedDepartureTimeFormatted
        guard let match = GtfsScheduleIndex.shared.matchDelay(
            lineRef: dep.lineRef,
            direction: dep.destinationName,
            stopName: stopName,
            expectedClockTime: expectedClock
        ) else {
            return DepartureComparison(
                id: dep.id,
                lineRef: dep.lineRef,
                lineName: dep.lineName,
                destinationName: dep.destinationName,
                routeColorHex: dep.routeColorHex,
                routeTextColorHex: dep.routeTextColorHex,
                aimedDepartureTimeFormatted: dep.aimedDepartureTimeFormatted,
                expectedDepartureTimeFormatted: dep.expectedDepartureTimeFormatted,
                delayMinutes: hasReliableSiriAimed ? dep.delayMinutes : 0,
                status: hasReliableSiriAimed ? dep.status : .onTime,
                isRealTime: dep.isRealTime,
                minutesUntilDeparture: dep.minutesUntilDeparture,
                comparisonLabel: hasReliableSiriAimed ? dep.comparisonLabel : "Écart inconnu (aucun horaire GTFS)",
                iconUrl: iconUrl,
                isDelayIndeterminate: !hasReliableSiriAimed,
                rawDelayMinutes: hasReliableSiriAimed ? dep.rawDelayMinutes : nil,
                hasRealGtfsMatch: hasReliableSiriAimed,
                vehicleRef: dep.vehicleRef
            )
        }

        // Si SIRI fournit déjà un horaire théorique fiable et que le match GTFS est douteux, conserver SIRI
        if hasReliableSiriAimed && match.isDelayIndeterminate {
            return DepartureComparison(
                id: dep.id,
                lineRef: dep.lineRef,
                lineName: dep.lineName,
                destinationName: dep.destinationName,
                routeColorHex: dep.routeColorHex,
                routeTextColorHex: dep.routeTextColorHex,
                aimedDepartureTimeFormatted: dep.aimedDepartureTimeFormatted,
                expectedDepartureTimeFormatted: dep.expectedDepartureTimeFormatted,
                delayMinutes: dep.delayMinutes,
                status: dep.status,
                isRealTime: dep.isRealTime,
                minutesUntilDeparture: dep.minutesUntilDeparture,
                comparisonLabel: dep.comparisonLabel,
                iconUrl: iconUrl,
                isDelayIndeterminate: false,
                rawDelayMinutes: dep.rawDelayMinutes,
                hasRealGtfsMatch: true,
                vehicleRef: dep.vehicleRef
            )
        }

        let diffLabel: String
        if match.isDelayIndeterminate {
            diffLabel = "Écart inconnu"
        } else if match.delayMinutes > 0 {
            diffLabel = "+\(match.delayMinutes) min"
        } else if match.delayMinutes < 0 {
            diffLabel = "\(match.delayMinutes) min"
        } else {
            diffLabel = "À l'heure"
        }

        return DepartureComparison(
            id: dep.id,
            lineRef: dep.lineRef,
            lineName: dep.lineName,
            destinationName: dep.destinationName,
            routeColorHex: dep.routeColorHex,
            routeTextColorHex: dep.routeTextColorHex,
            aimedDepartureTimeFormatted: match.aimedTimeFormatted,
            expectedDepartureTimeFormatted: expectedClock,
            delayMinutes: match.delayMinutes,
            status: match.status,
            isRealTime: dep.isRealTime,
            minutesUntilDeparture: dep.minutesUntilDeparture,
            comparisonLabel: "\(match.aimedTimeFormatted) GTFS → \(expectedClock) Temps réel [\(diffLabel)]",
            iconUrl: iconUrl,
            isDelayIndeterminate: match.isDelayIndeterminate,
            rawDelayMinutes: match.rawDelayMinutes,
            hasRealGtfsMatch: !match.isDelayIndeterminate,
            vehicleRef: dep.vehicleRef
        )
    }

    private func resolvePoleName(for stop: GtfsStop) -> String {
        if let parent = stop.parentStation?.trimmingCharacters(in: .whitespacesAndNewlines), !parent.isEmpty {
            return parent
        }
        if stop.stopId.hasPrefix("WEB_") {
            return String(stop.stopId.dropFirst(4)).replacingOccurrences(of: "_", with: " ")
        }
        let raw = stop.stopName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normRaw = normalizeForSearch(raw)
        if let openDataPole = cachedStopServings.first(where: {
            guard let p = $0.pole?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty else { return false }
            return normalizeForSearch($0.stopName) == normRaw
        })?.pole?.trimmingCharacters(in: .whitespacesAndNewlines) {
            return openDataPole
        }
        let lower = raw.lowercased()
        if lower.contains("bosquet") { return "Bosquet" }
        if lower.contains("gare de pau") || lower.contains("gare sncf") { return "Gare de Pau" }
        if lower.contains("verdun") { return "Place Verdun" }
        if lower.contains("catherine de bourbon") { return "Catherine de Bourbon" }
        if lower.contains("universit") { return "Université" }
        if lower.contains("cité multimédia") || lower.contains("cite multimedia") { return "Cité Multimédia" }
        if lower.contains("hôpital") || lower.contains("hopital") { return "Hôpital François Mitterrand" }
        return raw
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
            let parsedAimed = isoFormatter.date(from: visit.aimedDepartureTime)
            let parsedExpected = isoFormatter.date(from: visit.expectedDepartureTime)
            let hasReliableSiriTimes = parsedAimed != nil && parsedExpected != nil
            let aimedDate = parsedAimed ?? now
            let expectedDate = parsedExpected ?? aimedDate
            let waitMins = max(0, Int(round(expectedDate.timeIntervalSince(now) / 60.0)))
            let delayMins = hasReliableSiriTimes ? Int(round(expectedDate.timeIntervalSince(aimedDate) / 60.0)) : 0
            let colorHex = IdelisDefaults.lineColorHex(for: visit.lineRef)
            let textHex = IdelisDefaults.contrastTextHex(for: colorHex)

            let status: DepartureStatus = delayMins > 0 ? .delayed : (delayMins < 0 ? .early : .onTime)
            let cleanVehicleRef = visit.vehicleRef?.trimmingCharacters(in: .whitespacesAndNewlines)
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
                iconUrl: resolveLineIconUrl(lineRef: visit.lineRef),
                isDelayIndeterminate: !hasReliableSiriTimes,
                rawDelayMinutes: hasReliableSiriTimes ? delayMins : nil,
                hasRealGtfsMatch: hasReliableSiriTimes,
                vehicleRef: (cleanVehicleRef?.isEmpty == false) ? cleanVehicleRef : nil
            )
        }
    }

    // MARK: - Stop Search & Nearest Stop

    func searchStops(query: String) async throws -> [IdelisWebStop] {
        try await webScraper.autocompleteStops(searchTerm: query)
    }

    func saveWebStop(_ webStop: IdelisWebStop, lat: Double = 0.0, lon: Double = 0.0) -> GtfsStop {
        let stopId = Self.makeWebStopId(forPole: webStop.pole)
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
        // Priorité à l'endpoint officiel autocomplete_byLatLng d'idelis.fr (parité Android)
        if let nearby = try? await webScraper.autocompleteByLatLng(
            latitude: userLocation.coordinate.latitude,
            longitude: userLocation.coordinate.longitude
        ), let first = nearby.first {
            let saved = saveWebStop(first)
            return NearestStopResolution(stop: saved, distanceMeters: 0, matchedViaWebSearch: true)
        }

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
        if let webMatches = try? await searchStops(query: closest.stopName),
           let best = selectMostSimilarWebStop(targetName: closest.stopName, candidates: webMatches) {
            let saved = saveWebStop(best, lat: closest.stopLat, lon: closest.stopLon)
            return NearestStopResolution(stop: saved, distanceMeters: dist, matchedViaWebSearch: true)
        }

        return NearestStopResolution(stop: closest, distanceMeters: dist, matchedViaWebSearch: false)
    }

    private func normalizeForSearch(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func selectMostSimilarWebStop(targetName: String, candidates: [IdelisWebStop]) -> IdelisWebStop? {
        guard !candidates.isEmpty else { return nil }
        let targetNorm = normalizeForSearch(targetName)
        let targetTokens = Set(targetNorm.split(separator: " ").map(String.init))

        return candidates.max { a, b in
            scoreStop(candidate: a, targetNorm: targetNorm, targetTokens: targetTokens)
                < scoreStop(candidate: b, targetNorm: targetNorm, targetTokens: targetTokens)
        }
    }

    private func scoreStop(candidate: IdelisWebStop, targetNorm: String, targetTokens: Set<String>) -> Int {
        let candNorm = normalizeForSearch(candidate.name)
        if candNorm == targetNorm { return 1000 }
        let candTokens = Set(candNorm.split(separator: " ").map(String.init))
        let overlap = targetTokens.intersection(candTokens).count
        var score = overlap * 10
        if candNorm.contains(targetNorm) || targetNorm.contains(candNorm) {
            score += 25
        }
        return score
    }

    // MARK: - Route Stops Detail

    func buildRouteLineDetail(for departure: DepartureComparison, currentStopName: String, selectedDirection: String? = nil) async -> RouteLineDetail {
        let targetAliases = IdelisDefaults.lineCodeAliases(for: departure.lineRef)
        let isOvaligne = IdelisDefaults.isOvaligneLineCode(departure.lineRef)
        let canonicalCode = IdelisDefaults.canonicalLineCode(departure.lineRef)
        let destClean = IdelisDisplayFormatter.formatDestinationParts(departure.destinationName).destination
        let destNorm = normalizeForSearch(destClean)
        let destTokens = Set(destNorm.split(separator: " ").map(String.init))

        // 1. Priorité à l'ordre réel issu du GTFS (stop_sequence)
        let gtfsDirections = GtfsScheduleIndex.shared.routeDirections(for: departure.lineRef)
        if !gtfsDirections.isEmpty {
            let dirNames = gtfsDirections.map { $0.headsign }
            let chosenSeq: GtfsRouteDirectionSequence = {
                if let selectedDirection, let exact = gtfsDirections.first(where: { $0.headsign.caseInsensitiveCompare(selectedDirection) == .orderedSame }) {
                    return exact
                }
                if let best = gtfsDirections.max(by: { a, b in
                    directionMatchScore(candidate: a.headsign, targetNorm: destNorm, targetTokens: destTokens)
                        < directionMatchScore(candidate: b.headsign, targetNorm: destNorm, targetTokens: destTokens)
                }), directionMatchScore(candidate: best.headsign, targetNorm: destNorm, targetTokens: destTokens) > 0 {
                    return best
                }
                return gtfsDirections[0]
            }()

            let currentNorm = normalizeForSearch(currentStopName)
            let currentIdx = chosenSeq.stopNames.firstIndex {
                let sNorm = normalizeForSearch($0)
                return sNorm == currentNorm || sNorm.contains(currentNorm) || currentNorm.contains(sNorm)
            } ?? -1

            let items: [RouteStopItem] = chosenSeq.stopNames.enumerated().map { idx, rawName in
                RouteStopItem(
                    stopName: IdelisDisplayFormatter.formatLocationName(rawName),
                    canonicalName: rawName,
                    sequenceIndex: idx + 1,
                    isTerminus: idx == chosenSeq.stopNames.count - 1,
                    isStart: idx == 0,
                    isCurrentStop: idx == currentIdx,
                    isPassedBeforeCurrent: currentIdx >= 0 && idx < currentIdx,
                    commune: nil,
                    arrivalTimeFormatted: nil,
                    isArrivalRealTime: false
                )
            }

            let quaiLabel = IdelisDisplayFormatter.formatDestinationParts(departure.destinationName).quai
            let routeLongName = cachedRoutes.first(where: {
                !IdelisDefaults.lineCodeAliases(for: $0.lineCode).isDisjoint(with: targetAliases)
            })?.descriptif ?? departure.lineName

            return RouteLineDetail(
                lineCode: canonicalCode,
                lineLabel: IdelisDisplayFormatter.formatLineLabel(departure.lineRef),
                routeLongName: routeLongName,
                colorHex: isOvaligne ? IdelisDefaults.ovaligneColorHex : departure.routeColorHex,
                textColorHex: isOvaligne ? IdelisDefaults.ovaligneTextColorHex : departure.routeTextColorHex,
                iconUrl: isOvaligne ? nil : departure.iconUrl,
                availableDirections: dirNames,
                selectedDirection: chosenSeq.headsign,
                terminusName: items.last?.stopName ?? destClean,
                startName: items.first?.stopName ?? "",
                totalStopsCount: items.count,
                stops: items,
                quaiLabel: quaiLabel,
                waitMinutes: departure.minutesUntilDeparture,
                aimedTimeFormatted: departure.aimedDepartureTimeFormatted,
                expectedTimeFormatted: departure.expectedDepartureTimeFormatted,
                delayMinutes: departure.delayMinutes,
                departureStatus: departure.status,
                isRealTime: departure.isRealTime,
                isDelayIndeterminate: departure.isDelayIndeterminate,
                rawDelayMinutes: departure.rawDelayMinutes,
                stopsRemainingToTerminus: currentIdx >= 0 ? max(0, items.count - 1 - currentIdx) : nil,
                vehicleRef: departure.vehicleRef
            )
        }

        // 2. Fallback : OpenData StopServing avec reconnaissance des alias COX/FÉBUS/OVALIGNE
        if cachedStopServings.isEmpty {
            if let servings = try? await exploreService.downloadStopsByLineAndDirection() {
                cachedStopServings = servings
            }
        }

        let lineServings = cachedStopServings.filter {
            !IdelisDefaults.lineCodeAliases(for: $0.lineRef).isDisjoint(with: targetAliases)
        }
        let directions = Array(Set(lineServings.map { $0.direction }.filter { !$0.isEmpty })).sorted()
        let activeDir: String = {
            if let selectedDirection, directions.contains(selectedDirection) {
                return selectedDirection
            }
            if let best = directions.max(by: { a, b in
                directionMatchScore(candidate: a, targetNorm: destNorm, targetTokens: destTokens)
                    < directionMatchScore(candidate: b, targetNorm: destNorm, targetTokens: destTokens)
            }), directionMatchScore(candidate: best, targetNorm: destNorm, targetTokens: destTokens) > 0 {
                return best
            }
            return directions.first ?? destClean
        }()

        let dirServings = lineServings.filter { $0.direction == activeDir }
        let uniqueStops = dirServings.reduce(into: [StopServing]()) { acc, item in
            if !acc.contains(where: { $0.stopName.caseInsensitiveCompare(item.stopName) == .orderedSame }) {
                acc.append(item)
            }
        }

        let currentNorm = normalizeForSearch(currentStopName)
        let currentIdx = uniqueStops.firstIndex {
            let sNorm = normalizeForSearch($0.stopName)
            return sNorm == currentNorm || sNorm.contains(currentNorm) || currentNorm.contains(sNorm)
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
                commune: serving.commune,
                arrivalTimeFormatted: nil,
                isArrivalRealTime: false
            )
        }

        let quaiLabel = IdelisDisplayFormatter.formatDestinationParts(departure.destinationName).quai
        let routeLongName = cachedRoutes.first(where: {
            !IdelisDefaults.lineCodeAliases(for: $0.lineCode).isDisjoint(with: targetAliases)
        })?.descriptif ?? departure.lineName

        return RouteLineDetail(
            lineCode: canonicalCode,
            lineLabel: IdelisDisplayFormatter.formatLineLabel(departure.lineRef),
            routeLongName: routeLongName,
            colorHex: isOvaligne ? IdelisDefaults.ovaligneColorHex : departure.routeColorHex,
            textColorHex: isOvaligne ? IdelisDefaults.ovaligneTextColorHex : departure.routeTextColorHex,
            iconUrl: isOvaligne ? nil : departure.iconUrl,
            availableDirections: directions.isEmpty ? [activeDir] : directions,
            selectedDirection: activeDir,
            terminusName: items.last?.stopName ?? destClean,
            startName: items.first?.stopName ?? "",
            totalStopsCount: items.count,
            stops: items,
            quaiLabel: quaiLabel,
            waitMinutes: departure.minutesUntilDeparture,
            aimedTimeFormatted: departure.aimedDepartureTimeFormatted,
            expectedTimeFormatted: departure.expectedDepartureTimeFormatted,
            delayMinutes: departure.delayMinutes,
            departureStatus: departure.status,
            isRealTime: departure.isRealTime,
            isDelayIndeterminate: departure.isDelayIndeterminate,
            rawDelayMinutes: departure.rawDelayMinutes,
            stopsRemainingToTerminus: currentIdx >= 0 ? max(0, items.count - 1 - currentIdx) : nil,
            vehicleRef: departure.vehicleRef
        )
    }

    private func directionMatchScore(candidate: String, targetNorm: String, targetTokens: Set<String>) -> Int {
        let candNorm = normalizeForSearch(candidate)
        if candNorm.isEmpty || targetNorm.isEmpty { return 0 }
        if candNorm == targetNorm { return 100 }
        var score = 0
        if candNorm.contains(targetNorm) || targetNorm.contains(candNorm) { score += 40 }
        let candTokens = Set(candNorm.split(separator: " ").map(String.init))
        score += candTokens.intersection(targetTokens).count * 10
        return score
    }

    func resolveStop(byName stopName: String) -> GtfsStop {
        let trimmed = stopName.trimmingCharacters(in: .whitespacesAndNewlines)
        let norm = normalizeForSearch(trimmed)
        if let existing = prefs.savedStops.first(where: { normalizeForSearch($0.stopName) == norm }) {
            return existing
        }
        if let serving = cachedStopServings.first(where: { normalizeForSearch($0.stopName) == norm }) {
            let pole = serving.pole ?? serving.stopName
            return saveWebStop(IdelisWebStop(pole: pole, name: serving.stopName), lat: serving.lat, lon: serving.lon)
        }
        return saveWebStop(IdelisWebStop(pole: trimmed, name: trimmed))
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

    func fetchCurrentPeriod() async -> IdelisPeriod {
        if let webPeriod = await webScraper.fetchCurrentPeriodFromWeb() {
            return webPeriod
        }
        return currentDefaultPeriod()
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

    // MARK: - GTFS ZIP Sync (supporte export JSON OpenDataSoft ET URL ZIP directe)

    static func extractGtfsZipUrlFromJson(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data, options: []) else { return nil }

        func resolveUrl(_ raw: String?) -> String? {
            guard let clean = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !clean.isEmpty, clean.lowercased() != "null" else { return nil }
            if clean.lowercased().hasPrefix("http://") || clean.lowercased().hasPrefix("https://") {
                return clean
            }
            if clean.hasPrefix("//") { return "https:\(clean)" }
            if clean.hasPrefix("/") { return "https://data.idelis.fr\(clean)" }
            return nil
        }

        func extractFromRecord(_ obj: [String: Any]) -> (url: String?, format: String, filename: String, id: String) {
            let fichier = (obj["fichier"] as? [String: Any])
                ?? (obj["file"] as? [String: Any])
                ?? ((obj["fields"] as? [String: Any])?["fichier"] as? [String: Any])
            let url = resolveUrl(fichier?["url"] as? String)
            let format = (fichier?["format"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let filename = (fichier?["filename"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let id = (obj["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return (url, format, filename, id)
        }

        func searchArray(_ array: [[String: Any]]) -> String? {
            var fallback: String?
            for obj in array {
                let info = extractFromRecord(obj)
                guard let url = info.url else { continue }
                if fallback == nil { fallback = url }
                if info.id.caseInsensitiveCompare("GTFS") == .orderedSame
                    || info.format.caseInsensitiveCompare("zip") == .orderedSame
                    || info.filename.lowercased().hasSuffix(".zip") {
                    return url
                }
            }
            return fallback
        }

        if let array = json as? [[String: Any]] {
            return searchArray(array)
        }
        if let root = json as? [String: Any] {
            if let results = root["results"] as? [[String: Any]], !results.isEmpty {
                return searchArray(results)
            }
            return extractFromRecord(root).url
        }
        return nil
    }

    func syncGtfsArchive() async -> GtfsSyncReport {
        let urlStr = prefs.gtfsZipUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let initialUrl = URL(string: urlStr) else {
            return GtfsSyncReport(success: false, errorMessage: "URL GTFS invalide")
        }

        do {
            let (firstData, firstResponse) = try await URLSession.shared.data(from: initialUrl)
            if let http = firstResponse as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return GtfsSyncReport(success: false, errorMessage: "HTTP \(http.statusCode)")
            }

            let zipData: Data
            let isZip = firstData.count >= 2 && firstData[0] == 0x50 && firstData[1] == 0x4B
            if isZip {
                zipData = firstData
            } else {
                // Réponse JSON OpenDataSoft : extraire l'URL directe du gtfs.zip comme sur Android
                guard let extractedUrlStr = Self.extractGtfsZipUrlFromJson(firstData),
                      let zipUrl = URL(string: extractedUrlStr) else {
                    return GtfsSyncReport(
                        success: false,
                        errorMessage: "Impossible de trouver l'URL du fichier gtfs.zip dans la réponse OpenDataSoft. Ancien cache conservé."
                    )
                }
                let (downloadedZip, zipResponse) = try await URLSession.shared.data(from: zipUrl)
                if let http = zipResponse as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    return GtfsSyncReport(success: false, errorMessage: "HTTP \(http.statusCode) lors du téléchargement du ZIP GTFS.")
                }
                zipData = downloadedZip
            }

            let parsed = GtfsScheduleIndex.shared.updateFromZipData(zipData)
            guard parsed.success else {
                return GtfsSyncReport(
                    stopsCount: parsed.stopsCount,
                    routesCount: parsed.routesCount,
                    tripsCount: parsed.tripsCount,
                    stopTimesCount: parsed.stopTimesCount,
                    activePeriod: currentDefaultPeriod(),
                    downloadedFiles: parsed.files,
                    success: false,
                    errorMessage: parsed.errorMessage ?? "Archive GTFS invalide. Ancien cache conservé.",
                    sourceUsed: "Direct"
                )
            }

            prefs.lastGtfsSyncTimestamp = Date().timeIntervalSince1970

            return GtfsSyncReport(
                stopsCount: parsed.stopsCount,
                routesCount: parsed.routesCount,
                tripsCount: parsed.tripsCount,
                stopTimesCount: parsed.stopTimesCount,
                activePeriod: currentDefaultPeriod(),
                downloadedFiles: parsed.files,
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
