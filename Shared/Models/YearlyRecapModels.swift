import Foundation

struct StopStatEntry: Codable, Equatable {
    let stopKey: String
    let stopId: String
    let stopName: String
    var count: Int
}

struct LineStatEntry: Codable, Equatable {
    let lineRef: String
    let lineName: String
    let colorHex: String
    let textColorHex: String
    var iconUrl: String?
    var count: Int
}

struct CurrentYearDetailedStats: Codable, Equatable {
    let year: Int
    var openingsCount: Int = 0
    var stopCounts: [String: StopStatEntry] = [:]
    var lineCounts: [String: LineStatEntry] = [:]
    var hourCounts: [Int: Int] = [:]
    var dayOfWeekCounts: [Int: Int] = [:]
    var maxDelayMinutes: Int = 0
    var cumulativeDelayMinutes: Int = 0
    var delayObservationsCount: Int = 0
    var delayedCount: Int = 0
    var onTimeCount: Int = 0
    var earlyCount: Int = 0
}

struct TimeSlotSummary: Codable, Equatable {
    let label: String
    let shortLabel: String
    let peakHour: Int
    let peakHourCount: Int
    var peakDayLabel: String?
}

struct RankedStopStat: Codable, Identifiable, Equatable {
    var id: String { stopId }
    let stopId: String
    let stopName: String
    let count: Int
}

struct RankedLineStat: Codable, Identifiable, Equatable {
    var id: String { lineRef }
    let lineRef: String
    let lineName: String
    let colorHex: String
    let textColorHex: String
    var iconUrl: String?
    let count: Int
}

struct YearlyRecapSnapshot: Codable, Equatable {
    let year: Int
    let totalOpenings: Int
    let favoriteTimeSlot: TimeSlotSummary
    let topStops: [RankedStopStat]
    let favoriteLine: RankedLineStat?
    var topLines: [RankedLineStat] = []
    let maxDelayMinutes: Int
    let cumulativeDelayMinutes: Int
    var delayObservationsCount: Int = 0
    var delayedCount: Int = 0
    var onTimeCount: Int = 0
    var earlyCount: Int = 0
    var hourlyDistribution: [Int] = Array(repeating: 0, count: 24)
    var isCompacted: Bool = false
    var compactedAtMs: Int64?
}

struct YearComparisonSummary: Equatable {
    let previousYear: Int
    let currentYear: Int
    let previousOpenings: Int
    let currentOpenings: Int
    let openingsDelta: Int
    let openingsPercentChange: Int?
    let previousFavoriteStop: RankedStopStat?
    let currentFavoriteStop: RankedStopStat?
    let stopChanged: BooleanLiteralType
    let previousFavoriteLine: RankedLineStat?
    let currentFavoriteLine: RankedLineStat?
    let lineChanged: Bool
    let previousCumulativeDelayMinutes: Int
    let currentCumulativeDelayMinutes: Int
}

struct YearlyRecapPresentation: Identifiable, Equatable {
    var id: Int { snapshot.year }
    let snapshot: YearlyRecapSnapshot
    let comparison: YearComparisonSummary?
    let isCurrentYear: Bool
}

struct YearlyRecapIndexItem: Identifiable, Equatable {
    var id: Int { year }
    let year: Int
    let totalOpenings: Int
    let favoriteStopName: String?
    let favoriteLine: RankedLineStat?
    let cumulativeDelayMinutes: Int
    let maxDelayMinutes: Int
    let isCompacted: Bool
    let isCurrentYear: Bool
}
