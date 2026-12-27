import Foundation
import ZIPFoundation

struct GtfsTheoreticalEntry: Codable, Equatable {
    let lineRef: String
    let lineName: String
    let headsign: String
    let routeColorHex: String
    let routeTextColorHex: String
    let stopName: String
    let minutesOfDay: Int
}

struct GtfsRouteDirectionSequence: Codable, Equatable {
    let lineCode: String
    let headsign: String
    let stopNames: [String]
}

struct GtfsParseResult {
    let success: Bool
    let errorMessage: String?
    let files: [String]
    let stopsCount: Int
    let routesCount: Int
    let tripsCount: Int
    let stopTimesCount: Int
}

struct DelayMatchResult {
    let aimedTimeFormatted: String
    let delayMinutes: Int
    let status: DepartureStatus
    let isDelayIndeterminate: Bool
    let rawDelayMinutes: Int
}

final class GtfsScheduleIndex {
    static let shared = GtfsScheduleIndex()

    private struct CachePayload: Codable {
        let dateStr: String
        let entriesByStopKey: [String: [GtfsTheoreticalEntry]]
        let routeDirectionsByLine: [String: [GtfsRouteDirectionSequence]]?
    }

    private let cacheURL: URL
    private let queue = DispatchQueue(label: "com.kanooob.monfebus.gtfsindex")
    private var entriesByStopKey: [String: [GtfsTheoreticalEntry]] = [:]
    private var routeDirectionsByLine: [String: [GtfsRouteDirectionSequence]] = [:]
    private var loadedDateStr: String?

    private let parisTimeZone = TimeZone(identifier: "Europe/Paris") ?? .current

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheURL = docs.appendingPathComponent("gtfs_schedule_cache.json")
        loadFromDisk()
    }

    func todayString(now: Date = Date()) -> String {
        let df = DateFormatter()
        df.timeZone = parisTimeZone
        df.dateFormat = "yyyyMMdd"
        return df.string(from: now)
    }

    /// Vrai uniquement si l'index est non vide ET correspond à la date du jour (heure de Paris).
    var hasData: Bool {
        let today = todayString()
        return queue.sync {
            !entriesByStopKey.isEmpty && loadedDateStr == today
        }
    }

    /// Vrai si l'index en cache provient d'une journée précédente ou est vide.
    var isStaleForToday: Bool {
        let today = todayString()
        return queue.sync {
            entriesByStopKey.isEmpty || loadedDateStr != today
        }
    }

    // MARK: - Load & Persist

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: cacheURL),
              let payload = try? JSONDecoder().decode(CachePayload.self, from: data) else { return }
        let today = todayString()
        guard payload.dateStr == today, !payload.entriesByStopKey.isEmpty else {
            // Index périmé : on ne le charge pas comme index actif du jour
            return
        }
        self.entriesByStopKey = payload.entriesByStopKey
        self.routeDirectionsByLine = payload.routeDirectionsByLine ?? [:]
        self.loadedDateStr = payload.dateStr
    }

    private func persistToDisk(
        dateStr: String,
        index: [String: [GtfsTheoreticalEntry]],
        routeDirections: [String: [GtfsRouteDirectionSequence]]
    ) {
        let payload = CachePayload(
            dateStr: dateStr,
            entriesByStopKey: index,
            routeDirectionsByLine: routeDirections
        )
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    // MARK: - Route Direction Lookup (pour « Plus d'infos sur le bus »)

    func routeDirections(for lineRef: String) -> [GtfsRouteDirectionSequence] {
        let aliases = IdelisDefaults.lineCodeAliases(for: lineRef)
        let isOvaligne = IdelisDefaults.isOvaligneLineCode(lineRef)
        return queue.sync {
            var collected: [GtfsRouteDirectionSequence] = []
            for (key, sequences) in routeDirectionsByLine {
                let keyUpper = key.uppercased()
                let matchesExact = !IdelisDefaults.lineCodeAliases(for: keyUpper).isDisjoint(with: aliases)
                let matchesOvaligne = isOvaligne && IdelisDefaults.isOvaligneLineCode(keyUpper)
                if matchesExact || matchesOvaligne {
                    collected.append(contentsOf: sequences)
                }
            }
            return collected
        }
    }

    // MARK: - Parse GTFS ZIP (Validation stricte AVANT remplacement du cache)

    @discardableResult
    func updateFromZipData(_ data: Data) -> GtfsParseResult {
        guard data.count >= 4 else {
            return GtfsParseResult(
                success: false,
                errorMessage: "Archive GTFS vide ou invalide.",
                files: [],
                stopsCount: 0,
                routesCount: 0,
                tripsCount: 0,
                stopTimesCount: 0
            )
        }
        let bytes = [UInt8](data.prefix(2))
        guard bytes[0] == 0x50, bytes[1] == 0x4B else {
            return GtfsParseResult(
                success: false,
                errorMessage: "Le fichier téléchargé n'est pas une archive ZIP valide.",
                files: [],
                stopsCount: 0,
                routesCount: 0,
                tripsCount: 0,
                stopTimesCount: 0
            )
        }

        let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("idelis_gtfs_\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: tempZip) }

        do {
            try data.write(to: tempZip)
            let archive = try Archive(url: tempZip, accessMode: .read)
            var fileNames: [String] = []
            var fileContents: [String: String] = [:]
            let needed: Set<String> = [
                "calendar.txt",
                "calendar_dates.txt",
                "routes.txt",
                "stops.txt",
                "trips.txt",
                "stop_times.txt",
                "frequencies.txt"
            ]
            let required: [String] = ["routes.txt", "stops.txt", "trips.txt", "stop_times.txt"]

            for entry in archive {
                let name = entry.path.split(separator: "/").last.map(String.init) ?? entry.path
                if name.hasSuffix(".txt") { fileNames.append(name) }
                if needed.contains(name) {
                    var extracted = Data()
                    _ = try archive.extract(entry) { chunk in
                        extracted.append(chunk)
                    }
                    if let text = String(data: extracted, encoding: .utf8) ?? String(data: extracted, encoding: .isoLatin1) {
                        fileContents[name] = text
                    }
                }
            }

            let missingFiles = required.filter { fileContents[$0] == nil }
            if !missingFiles.isEmpty {
                return GtfsParseResult(
                    success: false,
                    errorMessage: "Archive GTFS incomplète : fichier(s) manquant(s) (\(missingFiles.joined(separator: ", "))). Ancien cache conservé.",
                    files: fileNames,
                    stopsCount: 0,
                    routesCount: 0,
                    tripsCount: 0,
                    stopTimesCount: 0
                )
            }

            let now = Date()
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = parisTimeZone
            let todayStr = todayString(now: now)
            let weekday = cal.component(.weekday, from: now) // 1 = Sun, 2 = Mon, ..., 7 = Sat

            // 1. Active service IDs for today (ne JAMAIS inclure tous les trips si calendar.txt est absent !)
            let activeServices = parseActiveServices(
                calendarTxt: fileContents["calendar.txt"],
                calendarDatesTxt: fileContents["calendar_dates.txt"],
                todayStr: todayStr,
                weekday: weekday
            )

            // 2. Routes metadata
            let routes = parseRoutes(fileContents["routes.txt"])
            if routes.isEmpty {
                return GtfsParseResult(
                    success: false,
                    errorMessage: "Archive GTFS invalide : aucune ligne exploitable. Ancien cache conservé.",
                    files: fileNames,
                    stopsCount: 0,
                    routesCount: 0,
                    tripsCount: 0,
                    stopTimesCount: 0
                )
            }

            // 3. Stops metadata
            let stops = parseStops(fileContents["stops.txt"])
            if stops.isEmpty {
                return GtfsParseResult(
                    success: false,
                    errorMessage: "Archive GTFS invalide : aucun arrêt exploitable. Ancien cache conservé.",
                    files: fileNames,
                    stopsCount: 0,
                    routesCount: routes.count,
                    tripsCount: 0,
                    stopTimesCount: 0
                )
            }

            // 4. Active trips metadata (strictement filtré par activeServices)
            let trips = parseActiveTrips(fileContents["trips.txt"], activeServices: activeServices)
            if trips.isEmpty {
                let reason = activeServices.isEmpty
                    ? "aucun service actif trouvé pour aujourd'hui (calendar/calendar_dates)"
                    : "aucun trajet actif exploitable"
                return GtfsParseResult(
                    success: false,
                    errorMessage: "Archive GTFS invalide : \(reason). Ancien cache conservé.",
                    files: fileNames,
                    stopsCount: stops.count,
                    routesCount: routes.count,
                    tripsCount: 0,
                    stopTimesCount: 0
                )
            }

            // 5. Frequencies (optionnel)
            let frequenciesByTrip = parseFrequencies(fileContents["frequencies.txt"])

            // 6. Parse stop_times pour les trips actifs + ordonnancement stop_sequence pour les itinéraires
            var newIndex: [String: [GtfsTheoreticalEntry]] = [:]
            var stopTimesByTrip: [String: [(seq: Int, stopName: String, depMins: Int)]] = [:]
            var stopTimesCount = 0

            if let stopTimesTxt = fileContents["stop_times.txt"] {
                let lines = stopTimesTxt.split(whereSeparator: \.isNewline)
                if let headerLine = lines.first {
                    let headers = parseCsvRow(String(headerLine)).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    let tripIdx = headers.firstIndex(of: "trip_id") ?? -1
                    let depIdx = headers.firstIndex(of: "departure_time") ?? -1
                    let arrIdx = headers.firstIndex(of: "arrival_time") ?? -1
                    let stopIdx = headers.firstIndex(of: "stop_id") ?? -1
                    let seqIdx = headers.firstIndex(of: "stop_sequence") ?? -1

                    if tripIdx >= 0 && (depIdx >= 0 || arrIdx >= 0) && stopIdx >= 0 {
                        let timeIdx = depIdx >= 0 ? depIdx : arrIdx
                        let minCols = max(tripIdx, timeIdx, stopIdx)
                        for line in lines.dropFirst() {
                            let cols = parseCsvRow(String(line))
                            guard cols.count > minCols else { continue }
                            let tripId = cols[tripIdx]
                            guard let trip = trips[tripId],
                                  let route = routes[trip.routeId],
                                  let stopName = stops[cols[stopIdx]] else { continue }

                            let rawDep = (depIdx >= 0 && cols.count > depIdx && !cols[depIdx].isEmpty) ? cols[depIdx] : (arrIdx >= 0 && cols.count > arrIdx ? cols[arrIdx] : "")
                            guard let mins = parseTimeToMinutes(rawDep) else { continue }

                            let stopKey = Self.normalizeStopKey(stopName)
                            guard !stopKey.isEmpty else { continue }

                            let seq = (seqIdx >= 0 && cols.count > seqIdx) ? (Int(cols[seqIdx]) ?? stopTimesByTrip[tripId, default: []].count) : stopTimesByTrip[tripId, default: []].count
                            stopTimesByTrip[tripId, default: []].append((seq: seq, stopName: stopName, depMins: mins))

                            if let freqs = frequenciesByTrip[tripId], !freqs.isEmpty {
                                // Sera étendu juste après pour connaître l'heure de départ de référence du trip
                            } else {
                                let entry = GtfsTheoreticalEntry(
                                    lineRef: route.canonicalCode,
                                    lineName: IdelisDisplayFormatter.formatLineLabel(route.canonicalCode),
                                    headsign: trip.headsign,
                                    routeColorHex: route.colorHex,
                                    routeTextColorHex: route.textColorHex,
                                    stopName: stopName,
                                    minutesOfDay: mins
                                )
                                newIndex[stopKey, default: []].append(entry)
                                stopTimesCount += 1
                            }
                        }
                    }
                }
            }

            // 7. Expansion des trips régis par frequencies.txt
            for (tripId, freqs) in frequenciesByTrip {
                guard let trip = trips[tripId],
                      let route = routes[trip.routeId],
                      var rawStops = stopTimesByTrip[tripId], !rawStops.isEmpty else { continue }
                rawStops.sort { $0.seq < $1.seq }
                guard let firstDep = rawStops.first?.depMins else { continue }

                for freq in freqs {
                    var currentStart = freq.startSeconds
                    while currentStart < freq.endSeconds {
                        let startMins = currentStart / 60
                        for item in rawStops {
                            let offset = item.depMins - firstDep
                            let depMins = startMins + offset
                            let stopKey = Self.normalizeStopKey(item.stopName)
                            guard !stopKey.isEmpty else { continue }
                            let entry = GtfsTheoreticalEntry(
                                lineRef: route.canonicalCode,
                                lineName: IdelisDisplayFormatter.formatLineLabel(route.canonicalCode),
                                headsign: trip.headsign,
                                routeColorHex: route.colorHex,
                                routeTextColorHex: route.textColorHex,
                                stopName: item.stopName,
                                minutesOfDay: depMins
                            )
                            newIndex[stopKey, default: []].append(entry)
                            stopTimesCount += 1
                        }
                        currentStart += freq.headwaySeconds
                    }
                }
            }

            guard stopTimesCount > 0, !newIndex.isEmpty else {
                return GtfsParseResult(
                    success: false,
                    errorMessage: "Archive GTFS invalide : aucun horaire exploitable généré pour aujourd'hui. Ancien cache conservé.",
                    files: fileNames,
                    stopsCount: stops.count,
                    routesCount: routes.count,
                    tripsCount: trips.count,
                    stopTimesCount: 0
                )
            }

            // 8. Construire les séquences ordonnées d'arrêts par ligne + direction
            var bestSequenceByLineAndHeadsign: [String: [String: [String]]] = [:]
            for (tripId, rawStops) in stopTimesByTrip {
                guard let trip = trips[tripId],
                      let route = routes[trip.routeId] else { continue }
                let ordered = rawStops.sorted { $0.seq < $1.seq }.map { $0.stopName }
                guard !ordered.isEmpty else { continue }

                let lineKey = route.canonicalCode.uppercased()
                let headsignKey = trip.headsign.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (ordered.last ?? "")
                    : trip.headsign.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !headsignKey.isEmpty else { continue }

                let existing = bestSequenceByLineAndHeadsign[lineKey]?[headsignKey]
                if existing == nil || ordered.count > existing!.count {
                    bestSequenceByLineAndHeadsign[lineKey, default: [:]][headsignKey] = ordered
                }
            }

            var newRouteDirections: [String: [GtfsRouteDirectionSequence]] = [:]
            for (lineKey, dirMap) in bestSequenceByLineAndHeadsign {
                let seqs = dirMap.keys.sorted().map { dir in
                    GtfsRouteDirectionSequence(lineCode: lineKey, headsign: dir, stopNames: dirMap[dir] ?? [])
                }
                newRouteDirections[lineKey] = seqs
            }

            // Sort each stop's departures chronologically
            for key in newIndex.keys {
                newIndex[key]?.sort { $0.minutesOfDay < $1.minutesOfDay }
            }

            // Remplacement atomique uniquement après validation complète !
            queue.sync {
                self.entriesByStopKey = newIndex
                self.routeDirectionsByLine = newRouteDirections
                self.loadedDateStr = todayStr
                persistToDisk(dateStr: todayStr, index: newIndex, routeDirections: newRouteDirections)
            }

            return GtfsParseResult(
                success: true,
                errorMessage: nil,
                files: fileNames,
                stopsCount: stops.count,
                routesCount: routes.count,
                tripsCount: trips.count,
                stopTimesCount: stopTimesCount
            )
        } catch {
            return GtfsParseResult(
                success: false,
                errorMessage: "Erreur lors de l'analyse de l'archive GTFS : \(error.localizedDescription). Ancien cache conservé.",
                files: [],
                stopsCount: 0,
                routesCount: 0,
                tripsCount: 0,
                stopTimesCount: 0
            )
        }
    }

    // MARK: - Delay Calculation (Real-time vs GTFS Theoretical)

    static let maxPlausibleDelayMinutes = 45

    func matchDelay(
        lineRef: String,
        direction: String,
        stopName: String,
        expectedClockTime: String
    ) -> DelayMatchResult? {
        guard let expectedMins = parseTimeToMinutes(expectedClockTime) else { return nil }
        let today = todayString()
        let stopKey = Self.normalizeStopKey(stopName)
        let targetAliases = IdelisDefaults.lineCodeAliases(for: lineRef)
        let dirNorm = Self.normalizeText(direction)

        let candidates: [GtfsTheoreticalEntry] = queue.sync {
            guard loadedDateStr == today else { return [] }
            return findEntries(forStopKey: stopKey).filter {
                !IdelisDefaults.lineCodeAliases(for: $0.lineRef).isDisjoint(with: targetAliases)
            }
        }
        guard !candidates.isEmpty else { return nil }

        // Prefer matching direction if possible
        let dirTokens = Set(dirNorm.split(separator: " ").map(String.init))
        let dirFiltered = candidates.filter { entry in
            let entryNorm = Self.normalizeText(entry.headsign)
            if entryNorm.isEmpty || dirNorm.isEmpty { return true }
            if entryNorm.contains(dirNorm) || dirNorm.contains(entryNorm) { return true }
            let entryTokens = Set(entryNorm.split(separator: " ").map(String.init))
            return !dirTokens.intersection(entryTokens).isEmpty
        }
        let pool = dirFiltered.isEmpty ? candidates : dirFiltered

        // Gestion de minuit via computeClockDiffMinutes (±720 min)
        guard let best = pool.min(by: {
            abs(IdelisDisplayFormatter.computeClockDiffMinutes(expectedMinutesOfDay: expectedMins, aimedMinutesOfDay: $0.minutesOfDay))
                < abs(IdelisDisplayFormatter.computeClockDiffMinutes(expectedMinutesOfDay: expectedMins, aimedMinutesOfDay: $1.minutesOfDay))
        }) else {
            return nil
        }

        let rawDiff = IdelisDisplayFormatter.computeClockDiffMinutes(
            expectedMinutesOfDay: expectedMins,
            aimedMinutesOfDay: best.minutesOfDay
        )
        let aimedFormatted = formatMinutes(best.minutesOfDay)
        // Garde-fou aligné sur Android (MAX_PLAUSIBLE_DELAY_MINUTES = 45)
        if abs(rawDiff) > Self.maxPlausibleDelayMinutes {
            return DelayMatchResult(
                aimedTimeFormatted: aimedFormatted,
                delayMinutes: 0,
                status: .onTime,
                isDelayIndeterminate: true,
                rawDelayMinutes: rawDiff
            )
        }

        let status: DepartureStatus = rawDiff > 0 ? .delayed : (rawDiff < 0 ? .early : .onTime)
        return DelayMatchResult(
            aimedTimeFormatted: aimedFormatted,
            delayMinutes: rawDiff,
            status: status,
            isDelayIndeterminate: false,
            rawDelayMinutes: rawDiff
        )
    }

    // MARK: - Theoretical Fallback Departures

    func upcomingTheoreticalDepartures(
        for stop: GtfsStop,
        limit: Int = 20,
        iconUrlResolver: (String) -> String? = { _ in nil }
    ) -> [DepartureComparison] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = parisTimeZone
        let now = Date()
        let today = todayString(now: now)
        let nowMins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)

        let stopKey = Self.normalizeStopKey(stop.stopName)
        let poleKey = stop.parentStation.map { Self.normalizeStopKey($0) } ?? ""

        let matching: [GtfsTheoreticalEntry] = queue.sync {
            guard loadedDateStr == today else { return [] }
            let primary = findEntries(forStopKey: stopKey)
            if !primary.isEmpty { return primary }
            return poleKey.isEmpty ? [] : findEntries(forStopKey: poleKey)
        }

        let upcoming = matching.filter { $0.minutesOfDay >= nowMins && $0.minutesOfDay <= nowMins + 180 }
        var seen = Set<String>()
        var results: [DepartureComparison] = []

        for (idx, entry) in upcoming.enumerated() {
            let clock = formatMinutes(entry.minutesOfDay)
            let dedup = "\(entry.lineRef.uppercased())|\(entry.headsign.lowercased())|\(clock)"
            guard seen.insert(dedup).inserted else { continue }

            let wait = max(0, entry.minutesOfDay - nowMins)
            results.append(DepartureComparison(
                id: "gtfs_\(entry.lineRef)_\(idx)_\(clock)",
                lineRef: entry.lineRef,
                lineName: entry.lineName,
                destinationName: entry.headsign,
                routeColorHex: entry.routeColorHex,
                routeTextColorHex: entry.routeTextColorHex,
                aimedDepartureTimeFormatted: clock,
                expectedDepartureTimeFormatted: nil,
                delayMinutes: 0,
                status: .theoreticalOnly,
                isRealTime: false,
                minutesUntilDeparture: wait,
                comparisonLabel: "Horaire théorique (GTFS)",
                iconUrl: iconUrlResolver(entry.lineRef)
            ))
            if results.count >= limit { break }
        }
        return results
    }

    // MARK: - Stop Key Lookup

    private func findEntries(forStopKey key: String) -> [GtfsTheoreticalEntry] {
        guard !key.isEmpty else { return [] }
        if let exact = entriesByStopKey[key] { return exact }
        var merged: [GtfsTheoreticalEntry] = []
        for (storedKey, entries) in entriesByStopKey {
            if storedKey.contains(key) || key.contains(storedKey) {
                merged.append(contentsOf: entries)
            }
        }
        return merged.sorted { $0.minutesOfDay < $1.minutesOfDay }
    }

    // MARK: - CSV Parsing Helpers

    private struct RouteMeta {
        let shortName: String
        let canonicalCode: String
        let colorHex: String
        let textColorHex: String
    }

    private struct TripMeta {
        let routeId: String
        let headsign: String
    }

    private struct FrequencyMeta {
        let startSeconds: Int
        let endSeconds: Int
        let headwaySeconds: Int
    }

    private func parseActiveServices(calendarTxt: String?, calendarDatesTxt: String?, todayStr: String, weekday: Int) -> Set<String> {
        var active = Set<String>()

        if let calTxt = calendarTxt {
            let lines = calTxt.split(whereSeparator: \.isNewline)
            if let headerLine = lines.first {
                let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
                let idIdx = h.firstIndex(of: "service_id") ?? -1
                let startIdx = h.firstIndex(of: "start_date") ?? -1
                let endIdx = h.firstIndex(of: "end_date") ?? -1
                let dayColName: String
                switch weekday {
                case 2: dayColName = "monday"
                case 3: dayColName = "tuesday"
                case 4: dayColName = "wednesday"
                case 5: dayColName = "thursday"
                case 6: dayColName = "friday"
                case 7: dayColName = "saturday"
                default: dayColName = "sunday"
                }
                let dayIdx = h.firstIndex(of: dayColName) ?? -1

                if idIdx >= 0 && startIdx >= 0 && endIdx >= 0 && dayIdx >= 0 {
                    let minCols = max(idIdx, startIdx, endIdx, dayIdx)
                    for line in lines.dropFirst() {
                        let cols = parseCsvRow(String(line))
                        guard cols.count > minCols else { continue }
                        if cols[dayIdx] == "1" && cols[startIdx] <= todayStr && todayStr <= cols[endIdx] {
                            active.insert(cols[idIdx])
                        }
                    }
                }
            }
        }

        if let datesTxt = calendarDatesTxt {
            let lines = datesTxt.split(whereSeparator: \.isNewline)
            if let headerLine = lines.first {
                let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
                let idIdx = h.firstIndex(of: "service_id") ?? -1
                let dateIdx = h.firstIndex(of: "date") ?? -1
                let typeIdx = h.firstIndex(of: "exception_type") ?? -1
                if idIdx >= 0 && dateIdx >= 0 && typeIdx >= 0 {
                    let minCols = max(idIdx, dateIdx, typeIdx)
                    for line in lines.dropFirst() {
                        let cols = parseCsvRow(String(line))
                        guard cols.count > minCols, cols[dateIdx] == todayStr else { continue }
                        if cols[typeIdx] == "1" {
                            active.insert(cols[idIdx])
                        } else if cols[typeIdx] == "2" {
                            active.remove(cols[idIdx])
                        }
                    }
                }
            }
        }

        return active
    }

    private func parseRoutes(_ txt: String?) -> [String: RouteMeta] {
        guard let txt else { return [:] }
        var map: [String: RouteMeta] = [:]
        let lines = txt.split(whereSeparator: \.isNewline)
        guard let headerLine = lines.first else { return map }
        let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
        let idIdx = h.firstIndex(of: "route_id") ?? -1
        let shortIdx = h.firstIndex(of: "route_short_name") ?? -1
        let longIdx = h.firstIndex(of: "route_long_name") ?? -1
        let colorIdx = h.firstIndex(of: "route_color") ?? -1
        let textIdx = h.firstIndex(of: "route_text_color") ?? -1
        guard idIdx >= 0 && shortIdx >= 0 else { return map }

        for line in lines.dropFirst() {
            let cols = parseCsvRow(String(line))
            guard cols.count > max(idIdx, shortIdx) else { continue }
            let shortName = cols[shortIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            let longName = (longIdx >= 0 && cols.count > longIdx) ? cols[longIdx].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let isOvaligneByLong = longName.localizedCaseInsensitiveContains("ovaligne")
            let canonicalCode = isOvaligneByLong ? IdelisDefaults.ovaligneLineCode : IdelisDefaults.canonicalLineCode(shortName.isEmpty ? cols[idIdx] : shortName)
            let rawColor = (colorIdx >= 0 && cols.count > colorIdx) ? cols[colorIdx] : ""
            let colorHex = IdelisDefaults.isOvaligneLineCode(canonicalCode)
                ? IdelisDefaults.ovaligneColorHex
                : (rawColor.isEmpty ? IdelisDefaults.lineColorHex(for: canonicalCode) : rawColor.replacingOccurrences(of: "#", with: ""))
            let rawText = (textIdx >= 0 && cols.count > textIdx) ? cols[textIdx] : ""
            let textHex = IdelisDefaults.isOvaligneLineCode(canonicalCode)
                ? IdelisDefaults.ovaligneTextColorHex
                : (rawText.isEmpty ? IdelisDefaults.contrastTextHex(for: colorHex) : rawText.replacingOccurrences(of: "#", with: ""))
            map[cols[idIdx]] = RouteMeta(shortName: shortName, canonicalCode: canonicalCode, colorHex: colorHex, textColorHex: textHex)
        }
        return map
    }

    private func parseStops(_ txt: String?) -> [String: String] {
        guard let txt else { return [:] }
        var map: [String: String] = [:]
        let lines = txt.split(whereSeparator: \.isNewline)
        guard let headerLine = lines.first else { return map }
        let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
        let idIdx = h.firstIndex(of: "stop_id") ?? -1
        let nameIdx = h.firstIndex(of: "stop_name") ?? -1
        guard idIdx >= 0 && nameIdx >= 0 else { return map }

        for line in lines.dropFirst() {
            let cols = parseCsvRow(String(line))
            guard cols.count > max(idIdx, nameIdx) else { continue }
            let id = cols[idIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            let name = cols[nameIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            if !id.isEmpty && !name.isEmpty {
                map[id] = name
            }
        }
        return map
    }

    private func parseActiveTrips(_ txt: String?, activeServices: Set<String>) -> [String: TripMeta] {
        guard let txt, !activeServices.isEmpty else { return [:] }
        var map: [String: TripMeta] = [:]
        let lines = txt.split(whereSeparator: \.isNewline)
        guard let headerLine = lines.first else { return map }
        let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
        let tripIdx = h.firstIndex(of: "trip_id") ?? -1
        let routeIdx = h.firstIndex(of: "route_id") ?? -1
        let svcIdx = h.firstIndex(of: "service_id") ?? -1
        let headIdx = h.firstIndex(of: "trip_headsign") ?? -1
        guard tripIdx >= 0 && routeIdx >= 0 && svcIdx >= 0 else { return map }

        let minCols = max(tripIdx, routeIdx, svcIdx)
        for line in lines.dropFirst() {
            let cols = parseCsvRow(String(line))
            guard cols.count > minCols else { continue }
            let svc = cols[svcIdx]
            if activeServices.contains(svc) {
                let head = (headIdx >= 0 && cols.count > headIdx) ? cols[headIdx] : ""
                map[cols[tripIdx]] = TripMeta(routeId: cols[routeIdx], headsign: head)
            }
        }
        return map
    }

    private func parseFrequencies(_ txt: String?) -> [String: [FrequencyMeta]] {
        guard let txt else { return [:] }
        var map: [String: [FrequencyMeta]] = [:]
        let lines = txt.split(whereSeparator: \.isNewline)
        guard let headerLine = lines.first else { return map }
        let h = parseCsvRow(String(headerLine)).map { $0.lowercased() }
        let tripIdx = h.firstIndex(of: "trip_id") ?? -1
        let startIdx = h.firstIndex(of: "start_time") ?? -1
        let endIdx = h.firstIndex(of: "end_time") ?? -1
        let headwayIdx = h.firstIndex(of: "headway_secs") ?? -1
        guard tripIdx >= 0 && startIdx >= 0 && endIdx >= 0 && headwayIdx >= 0 else { return map }

        let minCols = max(tripIdx, startIdx, endIdx, headwayIdx)
        for line in lines.dropFirst() {
            let cols = parseCsvRow(String(line))
            guard cols.count > minCols else { continue }
            guard let startSec = parseTimeToSeconds(cols[startIdx]),
                  let endSec = parseTimeToSeconds(cols[endIdx]),
                  let headway = Int(cols[headwayIdx]),
                  headway > 0, endSec > startSec else { continue }
            let tripId = cols[tripIdx]
            map[tripId, default: []].append(FrequencyMeta(startSeconds: startSec, endSeconds: endSec, headwaySeconds: headway))
        }
        return map
    }

    private func parseCsvRow(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        let clean = line.replacingOccurrences(of: "\u{FEFF}", with: "")
        for char in clean {
            if char == "\"" {
                inQuotes.toggle()
            } else if char == "," && !inQuotes {
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
        }
        result.append(current.trimmingCharacters(in: .whitespaces))
        return result
    }

    private func parseTimeToMinutes(_ raw: String) -> Int? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    private func parseTimeToSeconds(_ raw: String) -> Int? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...59).contains(m) else { return nil }
        let s = parts.count >= 3 ? (Int(parts[2]) ?? 0) : 0
        return h * 3600 + m * 60 + s
    }

    private func formatMinutes(_ mins: Int) -> String {
        let normalized = ((mins % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", normalized / 60, normalized % 60)
    }

    static func normalizeText(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizeStopKey(_ stopName: String) -> String {
        var s = normalizeText(stopName)
        s = s.replacingOccurrences(of: #"\bquai[s]?\s+[a-z0-9]+\b"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\bquai[s]?\b"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\bpole\b"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
