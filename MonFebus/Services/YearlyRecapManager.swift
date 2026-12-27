import Foundation

final class YearlyRecapManager {
    static let shared = YearlyRecapManager()

    private struct StoreState: Codable {
        var schemaVersion: Int = 2
        var detailedYears: [Int: CurrentYearDetailedStats] = [:]
        var compactedYears: [Int: YearlyRecapSnapshot] = [:]

        init(
            schemaVersion: Int = 2,
            detailedYears: [Int: CurrentYearDetailedStats] = [:],
            compactedYears: [Int: YearlyRecapSnapshot] = [:]
        ) {
            self.schemaVersion = schemaVersion
            self.detailedYears = detailedYears
            self.compactedYears = compactedYears
        }

        enum CodingKeys: String, CodingKey {
            case schemaVersion, detailedYears, compactedYears
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
            self.detailedYears = (try? c.decodeIfPresent([Int: CurrentYearDetailedStats].self, forKey: .detailedYears)) ?? [:]
            self.compactedYears = (try? c.decodeIfPresent([Int: YearlyRecapSnapshot].self, forKey: .compactedYears)) ?? [:]
        }
    }

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.kanooob.monfebus.yearlyrecap")
    private var state: StoreState
    private var observedPassageDelays: [String: Int] = [:]
    private var recentLineObservationMs: [String: TimeInterval] = [:]

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = docs.appendingPathComponent("yearly_recap_stats.json")
        if let data = try? Data(contentsOf: fileURL),
           let loaded = try? JSONDecoder().decode(StoreState.self, from: data) {
            self.state = loaded
        } else {
            self.state = StoreState()
        }
    }

    private var parisCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return cal
    }

    func currentYear() -> Int {
        parisCalendar.component(.year, from: Date())
    }

    func isDecember() -> Bool {
        parisCalendar.component(.month, from: Date()) == 12
    }

    // MARK: - Recording

    func recordAppOpen(initialStop: GtfsStop? = nil) {
        queue.sync {
            let now = Date()
            let cal = parisCalendar
            let year = cal.component(.year, from: now)
            let hour = cal.component(.hour, from: now)
            let weekday = cal.component(.weekday, from: now)

            compactElapsedYearsLocked(currentYear: year)

            var current = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
            current.openingsCount += 1
            current.hourCounts[hour, default: 0] += 1
            current.dayOfWeekCounts[weekday, default: 0] += 1
            if let stop = initialStop, !stop.stopName.isEmpty {
                incrementStop(&current.stopCounts, stop: stop)
            }
            state.detailedYears[year] = current
            persistLocked()
        }
    }

    func recordStopVisit(_ stop: GtfsStop) {
        guard !stop.stopName.isEmpty else { return }
        queue.sync {
            let now = Date()
            let cal = parisCalendar
            let year = cal.component(.year, from: now)
            let hour = cal.component(.hour, from: now)
            let weekday = cal.component(.weekday, from: now)

            compactElapsedYearsLocked(currentYear: year)

            var current = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
            incrementStop(&current.stopCounts, stop: stop)
            current.hourCounts[hour, default: 0] += 1
            current.dayOfWeekCounts[weekday, default: 0] += 1
            state.detailedYears[year] = current
            persistLocked()
        }
    }

    func recordDeparturesObserved(stop: GtfsStop, departures: [DepartureComparison]) {
        guard !departures.isEmpty else { return }
        queue.sync {
            let now = Date()
            let nowMs = now.timeIntervalSince1970
            let year = parisCalendar.component(.year, from: now)

            compactElapsedYearsLocked(currentYear: year)
            var current = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
            var changed = false

            for dep in departures {
                let rawLineKey = dep.lineRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                guard !rawLineKey.isEmpty else { continue }
                let lineKey = IdelisDefaults.canonicalLineCode(rawLineKey)
                let lineDisplayName = IdelisDisplayFormatter.formatLineLabel(lineKey)
                let lineColor = IdelisDefaults.isOvaligneLineCode(lineKey) ? IdelisDefaults.ovaligneColorHex : dep.routeColorHex
                let lineTextColor = IdelisDefaults.isOvaligneLineCode(lineKey) ? IdelisDefaults.ovaligneTextColorHex : dep.routeTextColorHex

                let cooldownKey = "\(stop.stopId)_\(lineKey)"
                let lastSeen = recentLineObservationMs[cooldownKey] ?? 0
                if nowMs - lastSeen >= 600 {
                    recentLineObservationMs[cooldownKey] = nowMs
                    var entry = current.lineCounts[lineKey] ?? LineStatEntry(
                        lineRef: lineKey,
                        lineName: lineDisplayName,
                        colorHex: lineColor,
                        textColorHex: lineTextColor,
                        iconUrl: IdelisDefaults.isOvaligneLineCode(lineKey) ? nil : dep.iconUrl,
                        count: 0
                    )
                    entry.count += 1
                    if entry.iconUrl == nil && !IdelisDefaults.isOvaligneLineCode(lineKey) { entry.iconUrl = dep.iconUrl }
                    current.lineCounts[lineKey] = entry
                    changed = true
                }

                // Ne jamais compter un passage sans match GTFS réel comme ponctuel dans le Wrapped !
                if dep.isRealTime && dep.hasRealGtfsMatch && !dep.isDelayIndeterminate {
                    let passageKey = "\(stop.stopId)_\(lineKey)_\(dep.aimedDepartureTimeFormatted)"
                    let previousDelay = observedPassageDelays[passageKey]
                    let delay = dep.delayMinutes
                    if previousDelay == nil || previousDelay != delay {
                        let deltaDelay = delay - (previousDelay ?? 0)
                        observedPassageDelays[passageKey] = delay
                        if previousDelay == nil {
                            current.delayObservationsCount += 1
                            if delay > 0 { current.delayedCount += 1 }
                            else if delay < 0 { current.earlyCount += 1 }
                            else { current.onTimeCount += 1 }
                        }
                        current.cumulativeDelayMinutes += deltaDelay
                        if delay > current.maxDelayMinutes {
                            current.maxDelayMinutes = delay
                        }
                        changed = true
                    }
                }
            }

            if changed {
                if observedPassageDelays.count > 600 {
                    observedPassageDelays.removeAll()
                }
                state.detailedYears[year] = current
                persistLocked()
            }
        }
    }

    // MARK: - Queries & Presentations

    func getCurrentYearSummary() -> (openings: Int, favoriteLine: RankedLineStat?) {
        queue.sync {
            let year = currentYear()
            let detailed = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
            let snap = buildSnapshot(from: detailed, isCompacted: false)
            return (snap.totalOpenings, snap.favoriteLine)
        }
    }

    func getIndexItems() -> [YearlyRecapIndexItem] {
        queue.sync {
            let curYear = currentYear()
            compactElapsedYearsLocked(currentYear: curYear)
            var years = Set(state.compactedYears.keys)
            years.insert(curYear)

            return years.sorted(by: >).map { year in
                let snap: YearlyRecapSnapshot
                if let compacted = state.compactedYears[year] {
                    snap = compacted
                } else {
                    let detailed = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
                    snap = buildSnapshot(from: detailed, isCompacted: false)
                }
                return YearlyRecapIndexItem(
                    year: year,
                    totalOpenings: snap.totalOpenings,
                    favoriteStopName: snap.topStops.first?.stopName,
                    favoriteLine: snap.favoriteLine,
                    cumulativeDelayMinutes: snap.cumulativeDelayMinutes,
                    maxDelayMinutes: snap.maxDelayMinutes,
                    isCompacted: snap.isCompacted,
                    isCurrentYear: year == curYear
                )
            }
        }
    }

    func buildPresentation(for year: Int) -> YearlyRecapPresentation {
        queue.sync {
            let curYear = currentYear()
            compactElapsedYearsLocked(currentYear: curYear)

            let snapshot: YearlyRecapSnapshot
            if let compacted = state.compactedYears[year] {
                snapshot = compacted
            } else {
                let detailed = state.detailedYears[year] ?? CurrentYearDetailedStats(year: year)
                snapshot = buildSnapshot(from: detailed, isCompacted: false)
            }

            // Comparer avec l'année compactée précédente la plus récente (< year)
            let comparison: YearComparisonSummary?
            if let prevYear = state.compactedYears.keys.filter({ $0 < year }).max(),
               let prevSnap = state.compactedYears[prevYear] {
                let delta = snapshot.totalOpenings - prevSnap.totalOpenings
                let pct = prevSnap.totalOpenings > 0
                    ? Int(round(Double(delta) / Double(prevSnap.totalOpenings) * 100.0))
                    : nil
                comparison = YearComparisonSummary(
                    previousYear: prevYear,
                    currentYear: year,
                    previousOpenings: prevSnap.totalOpenings,
                    currentOpenings: snapshot.totalOpenings,
                    openingsDelta: delta,
                    openingsPercentChange: pct,
                    previousFavoriteStop: prevSnap.topStops.first,
                    currentFavoriteStop: snapshot.topStops.first,
                    stopChanged: prevSnap.topStops.first?.stopId != snapshot.topStops.first?.stopId,
                    previousFavoriteLine: prevSnap.favoriteLine,
                    currentFavoriteLine: snapshot.favoriteLine,
                    lineChanged: prevSnap.favoriteLine?.lineRef != snapshot.favoriteLine?.lineRef,
                    previousCumulativeDelayMinutes: prevSnap.cumulativeDelayMinutes,
                    currentCumulativeDelayMinutes: snapshot.cumulativeDelayMinutes
                )
            } else {
                comparison = nil
            }

            return YearlyRecapPresentation(
                snapshot: snapshot,
                comparison: comparison,
                isCurrentYear: year == curYear
            )
        }
    }

    // MARK: - Lightweight Backup (Snapshots compactés)

    func exportCompactedSnapshots() -> [YearlyRecapSnapshot] {
        queue.sync {
            let curYear = currentYear()
            compactElapsedYearsLocked(currentYear: curYear)
            return state.compactedYears.values.sorted { $0.year < $1.year }
        }
    }

    func mergeCompactedSnapshots(_ incoming: [YearlyRecapSnapshot]) {
        guard !incoming.isEmpty else { return }
        queue.sync {
            let curYear = currentYear()
            var changed = false
            for snap in incoming where snap.year < curYear {
                if let existing = state.compactedYears[snap.year] {
                    let incomingBetter = snap.totalOpenings > existing.totalOpenings
                        || (snap.totalOpenings == existing.totalOpenings && (snap.compactedAtMs ?? 0) > (existing.compactedAtMs ?? 0))
                    if incomingBetter {
                        state.compactedYears[snap.year] = snap
                        changed = true
                    }
                } else {
                    state.compactedYears[snap.year] = snap
                    changed = true
                }
            }
            if changed {
                persistLocked()
            }
        }
    }

    // MARK: - Helpers

    private func incrementStop(_ map: inout [String: StopStatEntry], stop: GtfsStop) {
        let key = stop.stopName
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        var entry = map[key] ?? StopStatEntry(
            stopKey: key,
            stopId: stop.stopId,
            stopName: IdelisDisplayFormatter.formatLocationName(stop.stopName),
            count: 0
        )
        entry.count += 1
        map[key] = entry
    }

    private func compactElapsedYearsLocked(currentYear: Int) {
        let elapsed = state.detailedYears.keys.filter { $0 < currentYear }
        guard !elapsed.isEmpty else { return }
        for year in elapsed {
            if let detailed = state.detailedYears[year] {
                state.compactedYears[year] = buildSnapshot(from: detailed, isCompacted: true)
            }
            state.detailedYears.removeValue(forKey: year)
        }
        persistLocked()
    }

    private func buildSnapshot(from detailed: CurrentYearDetailedStats, isCompacted: Bool) -> YearlyRecapSnapshot {
        let topStops = detailed.stopCounts.values
            .sorted { $0.count > $1.count }
            .prefix(3)
            .map { RankedStopStat(stopId: $0.stopId, stopName: $0.stopName, count: $0.count) }

        let topLines = detailed.lineCounts.values
            .sorted { $0.count > $1.count }
            .prefix(5)
            .map {
                RankedLineStat(
                    lineRef: $0.lineRef,
                    lineName: $0.lineName,
                    colorHex: $0.colorHex,
                    textColorHex: $0.textColorHex,
                    iconUrl: $0.iconUrl,
                    count: $0.count
                )
            }

        var hourly = Array(repeating: 0, count: 24)
        for (hour, count) in detailed.hourCounts where (0...23).contains(hour) {
            hourly[hour] = count
        }

        let peakHourEntry = detailed.hourCounts.max { $0.value < $1.value }
        let peakHour = peakHourEntry?.key ?? 8
        let peakCount = peakHourEntry?.value ?? 0
        let periodLabel: String
        switch peakHour {
        case 5...11: periodLabel = "Matin"
        case 12...13: periodLabel = "Midi"
        case 14...17: periodLabel = "Après-midi"
        case 18...21: periodLabel = "Soirée"
        default: periodLabel = "Nuit"
        }
        let nextHour = (peakHour + 1) % 24
        let shortLabel = String(format: "%02dh – %02dh", peakHour, nextHour)

        let weekdayNames = [1: "Dimanche", 2: "Lundi", 3: "Mardi", 4: "Mercredi", 5: "Jeudi", 6: "Vendredi", 7: "Samedi"]
        let peakDay = detailed.dayOfWeekCounts.max { $0.value < $1.value }.flatMap { weekdayNames[$0.key] }

        let slot = TimeSlotSummary(
            label: "\(periodLabel) (\(shortLabel))",
            shortLabel: shortLabel,
            peakHour: peakHour,
            peakHourCount: peakCount,
            peakDayLabel: peakDay
        )

        return YearlyRecapSnapshot(
            year: detailed.year,
            totalOpenings: detailed.openingsCount,
            favoriteTimeSlot: slot,
            topStops: Array(topStops),
            favoriteLine: topLines.first,
            topLines: Array(topLines),
            maxDelayMinutes: detailed.maxDelayMinutes,
            cumulativeDelayMinutes: detailed.cumulativeDelayMinutes,
            delayObservationsCount: detailed.delayObservationsCount,
            delayedCount: detailed.delayedCount,
            onTimeCount: detailed.onTimeCount,
            earlyCount: detailed.earlyCount,
            hourlyDistribution: hourly,
            isCompacted: isCompacted,
            compactedAtMs: isCompacted ? Int64(Date().timeIntervalSince1970 * 1000) : nil
        )
    }

    private func persistLocked() {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
