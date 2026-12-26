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
    }

    private let cacheURL: URL
    private let queue = DispatchQueue(label: "com.kanooob.monfebus.gtfsindex")
    private var entriesByStopKey: [String: [GtfsTheoreticalEntry]] = [:]
    private var loadedDateStr: String?

    private let parisTimeZone = TimeZone(identifier: "Europe/Paris") ?? .current

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheURL = docs.appendingPathComponent("gtfs_schedule_cache.json")
        loadFromDisk()
    }

    var hasData: Bool {
        queue.sync { !entriesByStopKey.isEmpty }
    }

    // MARK: - Load & Persist

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: cacheURL),
              let payload = try? JSONDecoder().decode(CachePayload.self, from: data) else { return }
        self.entriesByStopKey = payload.entriesByStopKey
        self.loadedDateStr = payload.dateStr
    }

    private func persistToDisk(dateStr: String, index: [String: [GtfsTheoreticalEntry]]) {
        let payload = CachePayload(dateStr: dateStr, entriesByStopKey: index)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    // MARK: - Parse GTFS ZIP

    @discardableResult
    func updateFromZipData(_ data: Data) -> (files: [String], stopsCount: Int, routesCount: Int) {
        let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("idelis_gtfs_\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: tempZip) }

        do {
            try data.write(to: tempZip)
            let archive = try Archive(url: tempZip, accessMode: .read)
            var fileNames: [String] = []
            var fileContents: [String: String] = [:]
            let needed: Set<String> = ["calendar.txt", "calendar_dates.txt", "routes.txt", "stops.txt", "trips.txt", "stop_times.txt"]

            for entry in archive {
                let name = entry.path.split(separator: "/").last.map(String.init) ?? entry.path
                if name.hasSuffix(".txt") { fileNames.append(name) }
                if needed.contains(name) {
                    var extracted = Data()
                    _ = try archive.extract(entry) { chunk in
                        extracted.append(chunk)
                    }
                    if let text = String(data: extracted, encoding: .utf8) {
                        fileContents[name] = text
                    }
                }
            }

            let now = Date()
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = parisTimeZone
            let df = DateFormatter()
            df.timeZone = parisTimeZone
            df.dateFormat = "yyyyMMdd"
            let todayStr = df.string(from: now)
            let weekday = cal.component(.weekday, from: now) // 1 = Sun, 2 = Mon, ..., 7 = Sat

            // 1. Active service IDs for today
            let activeServices = parseActiveServices(
                calendarTxt: fileContents["calendar.txt"],
                calendarDatesTxt: fileContents["calendar_dates.txt"],
                todayStr: todayStr,
                weekday: weekday
            )

            // 2. Routes metadata
            let routes = parseRoutes(fileContents["routes.txt"])

            // 3. Stops metadata
            let stops = parseStops(fileContents["stops.txt"])

            // 4. Active trips metadata
            let trips = parseActiveTrips(fileContents["trips.txt"], activeServices: activeServices)

            // 5. Build stop_times index for active trips
            var newIndex: [String: [GtfsTheoreticalEntry]] = [:]
            if let stopTimesTxt = fileContents["stop_times.txt"], !trips.isEmpty {
                let lines = stopTimesTxt.split(whereSeparator: \.isNewline)
                if let headerLine = lines.first {
                    let headers = parseCsvRow(String(headerLine)).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    let tripIdx = headers.firstIndex(of: "trip_id") ?? -1
                    let depIdx = headers.firstIndex(of: "departure_time") ?? -1
                    let stopIdx = headers.firstIndex(of: "stop_id") ?? -1

                    if tripIdx >= 0 && depIdx >= 0 && stopIdx >= 0 {
                        let minCols = max(tripIdx, depIdx, stopIdx)
                        for line in lines.dropFirst() {
                            let cols = parseCsvRow(String(line))
                            guard cols.count > minCols else { continue }
                            let tripId = cols[tripIdx]
                            guard let trip = trips[tripId],
                                  let route = routes[trip.routeId],
                                  let stopName = stops[cols[stopIdx]],
                                  let mins = parseTimeToMinutes(cols[depIdx]) else { continue }

                            let stopKey = Self.normalizeStopKey(stopName)
                            guard !stopKey.isEmpty else { continue }

                            let entry = GtfsTheoreticalEntry(
                                lineRef: route.shortName,
                                lineName: IdelisDisplayFormatter.formatLineLabel(route.shortName),
                                headsign: trip.headsign,
                                routeColorHex: route.colorHex,
                                routeTextColorHex: route.textColorHex,
                                stopName: stopName,
                                minutesOfDay: mins
                            )
                            newIndex[stopKey, default: []].append(entry)
                        }
                    }
                }
            }

            // Sort each stop's departures chronologically
            for key in newIndex.keys {
                newIndex[key]?.sort { $0.minutesOfDay < $1.minutesOfDay }
            }

            queue.sync {
                self.entriesByStopKey = newIndex
                self.loadedDateStr = todayStr
                persistToDisk(dateStr: todayStr, index: newIndex)
            }

            return (fileNames, stops.count, routes.count)
        } catch {
            return ([], 0, 0)
        }
    }

    // MARK: - Delay Calculation (Real-time vs GTFS Theoretical)

    static let maxPlausibleDelayMinutes = 45

    private static func lineCodeAliases(for raw: String) -> Set<String> {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let clean = upper
            .replacingOccurrences(of: "LIGNE ", with: "")
            .replacingOccurrences(of: "CHRONOBUS ", with: "")
            .replacingOccurrences(of: "TEMPORIS ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var aliases: Set<String> = [upper, clean]
        if clean == "F" || clean == "FÉBUS" || clean == "FEBUS" {
            aliases.formUnion(["F", "FÉBUS", "FEBUS"])
        } else if clean == "COXI" || clean == "COX" || clean == "COXITIS" || clean == "NAVETTE" || clean == "NCV" {
            aliases.formUnion(["COXI", "COX", "COXITIS", "NAVETTE", "NCV"])
        }
        return aliases
    }

    func matchDelay(
        lineRef: String,
        direction: String,
        stopName: String,
        expectedClockTime: String
    ) -> DelayMatchResult? {
        guard let expectedMins = parseTimeToMinutes(expectedClockTime) else { return nil }
        let stopKey = Self.normalizeStopKey(stopName)
        let targetAliases = Self.lineCodeAliases(for: lineRef)
        let dirNorm = Self.normalizeText(direction)

        let candidates: [GtfsTheoreticalEntry] = queue.sync {
            findEntries(forStopKey: stopKey).filter {
                !Self.lineCodeAliases(for: $0.lineRef).isDisjoint(with: targetAliases)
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

        guard let best = pool.min(by: { abs(expectedMins - $0.minutesOfDay) < abs(expectedMins - $1.minutesOfDay) }) else {
            return nil
        }

        let rawDiff = expectedMins - best.minutesOfDay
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
        let nowMins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)

        let stopKey = Self.normalizeStopKey(stop.stopName)
        let poleKey = stop.parentStation.map { Self.normalizeStopKey($0) } ?? ""

        let matching: [GtfsTheoreticalEntry] = queue.sync {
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
        // Fuzzy fallback: combine matching platforms/quais of same pole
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
        let colorHex: String
        let textColorHex: String
    }

    private struct TripMeta {
        let routeId: String
        let headsign: String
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
        let colorIdx = h.firstIndex(of: "route_color") ?? -1
        let textIdx = h.firstIndex(of: "route_text_color") ?? -1
        guard idIdx >= 0 && shortIdx >= 0 else { return map }

        for line in lines.dropFirst() {
            let cols = parseCsvRow(String(line))
            guard cols.count > max(idIdx, shortIdx) else { continue }
            let shortName = cols[shortIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            let rawColor = (colorIdx >= 0 && cols.count > colorIdx) ? cols[colorIdx] : ""
            let colorHex = rawColor.isEmpty ? IdelisDefaults.lineColorHex(for: shortName) : rawColor.replacingOccurrences(of: "#", with: "")
            let rawText = (textIdx >= 0 && cols.count > textIdx) ? cols[textIdx] : ""
            let textHex = rawText.isEmpty ? IdelisDefaults.contrastTextHex(for: colorHex) : rawText.replacingOccurrences(of: "#", with: "")
            map[cols[idIdx]] = RouteMeta(shortName: shortName, colorHex: colorHex, textColorHex: textHex)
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
            map[cols[idIdx]] = cols[nameIdx]
        }
        return map
    }

    private func parseActiveTrips(_ txt: String?, activeServices: Set<String>) -> [String: TripMeta] {
        guard let txt else { return [:] }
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
            if activeServices.isEmpty || activeServices.contains(svc) {
                let head = (headIdx >= 0 && cols.count > headIdx) ? cols[headIdx] : ""
                map[cols[tripIdx]] = TripMeta(routeId: cols[routeIdx], headsign: head)
            }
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
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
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
