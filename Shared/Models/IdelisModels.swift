import Foundation
import SwiftUI

// MARK: - Settings & Enums

enum ThemeMode: String, CaseIterable, Codable, Identifiable {
    case light = "LIGHT"
    case dark = "DARK"
    case system = "SYSTEM"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .light: return "Clair"
        case .dark: return "Sombre"
        case .system: return "Système"
        }
    }
}

enum InAppRefreshFrequency: Int, CaseIterable, Codable, Identifiable {
    case every45Sec = 45
    case every1Min = 60
    case every2Min = 120
    case every3Min = 180
    case every5Min = 300
    case every10Min = 600
    case onOpenOrStopChange = 0

    var id: Int { rawValue }
    var intervalSeconds: Int { rawValue }
    var label: String {
        switch self {
        case .every45Sec: return "Toutes les 45 secondes"
        case .every1Min: return "Toutes les minutes"
        case .every2Min: return "Toutes les 2 min"
        case .every3Min: return "Toutes les 3 min"
        case .every5Min: return "Toutes les 5 min"
        case .every10Min: return "Toutes les 10 min"
        case .onOpenOrStopChange: return "À l'ouverture ou au changement d'arrêt"
        }
    }
}

enum WidgetRefreshFrequency: Int, CaseIterable, Codable, Identifiable {
    case every5Min = 5
    case every15Min = 15
    case every30Min = 30
    case manualOnly = 0

    var id: Int { rawValue }
    var intervalMinutes: Int { rawValue }
    var label: String {
        switch self {
        case .every5Min: return "Toutes les 5 min"
        case .every15Min: return "Toutes les 15 min"
        case .every30Min: return "Toutes les 30 min"
        case .manualOnly: return "Manuelle uniquement (et à l'ouverture de l'application)"
        }
    }
}

enum GtfsSyncFrequency: String, CaseIterable, Codable, Identifiable {
    case every2Hours = "EVERY_2_HOURS"
    case twiceADay = "TWICE_A_DAY"
    case daily = "DAILY"
    case dailyOnOpen = "DAILY_ON_OPEN"
    case weekly = "WEEKLY"
    case never = "NEVER"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .every2Hours: return "Toutes les 2 heures"
        case .twiceADay: return "2 fois par jour"
        case .daily: return "Quotidienne"
        case .dailyOnOpen: return "Quotidienne à l'ouverture"
        case .weekly: return "Hebdomadaire"
        case .never: return "Jamais"
        }
    }

    var intervalSeconds: TimeInterval {
        switch self {
        case .every2Hours: return 2 * 3600
        case .twiceADay: return 12 * 3600
        case .daily, .dailyOnOpen: return 24 * 3600
        case .weekly: return 7 * 24 * 3600
        case .never: return 0
        }
    }
}

enum TrafficRefreshFrequency: String, CaseIterable, Codable, Identifiable {
    case every30Min = "EVERY_30_MIN"
    case every1Hour = "EVERY_1_HOUR"
    case every2Hours = "EVERY_2_HOURS"
    case every5Hours = "EVERY_5_HOURS"
    case daily = "DAILY"
    case never = "NEVER"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .every30Min: return "Toutes les 30 min"
        case .every1Hour: return "Toutes les heures"
        case .every2Hours: return "Toutes les 2 heures"
        case .every5Hours: return "Toutes les 5 heures"
        case .daily: return "Tous les jours"
        case .never: return "Jamais"
        }
    }

    var intervalSeconds: TimeInterval {
        switch self {
        case .every30Min: return 30 * 60
        case .every1Hour: return 3600
        case .every2Hours: return 2 * 3600
        case .every5Hours: return 5 * 3600
        case .daily: return 24 * 3600
        case .never: return 0
        }
    }
}

// MARK: - Transit & GTFS Models

struct GtfsStop: Codable, Identifiable, Equatable, Hashable {
    var id: String { stopId }
    let stopId: String
    let stopName: String
    var stopDesc: String?
    var stopLat: Double
    var stopLon: Double
    var locationType: Int
    var parentStation: String?
    var wheelchairBoarding: Int

    init(
        stopId: String,
        stopName: String,
        stopDesc: String? = nil,
        stopLat: Double = 0.0,
        stopLon: Double = 0.0,
        locationType: Int = 0,
        parentStation: String? = nil,
        wheelchairBoarding: Int = 1
    ) {
        self.stopId = stopId
        self.stopName = stopName
        self.stopDesc = stopDesc
        self.stopLat = stopLat
        self.stopLon = stopLon
        self.locationType = locationType
        self.parentStation = parentStation
        self.wheelchairBoarding = wheelchairBoarding
    }
}

struct GtfsRoute: Codable, Identifiable, Equatable {
    var id: String { routeId }
    let routeId: String
    let routeShortName: String
    let routeLongName: String
    let routeColor: String
    let routeTextColor: String
    let routeType: Int

    init(
        routeId: String,
        routeShortName: String,
        routeLongName: String,
        routeColor: String,
        routeTextColor: String = "FFFFFF",
        routeType: Int = 3
    ) {
        self.routeId = routeId
        self.routeShortName = routeShortName
        self.routeLongName = routeLongName
        self.routeColor = routeColor
        self.routeTextColor = routeTextColor
        self.routeType = routeType
    }
}

enum DepartureStatus: String, Codable {
    case onTime = "ON_TIME"
    case delayed = "DELAYED"
    case early = "EARLY"
    case theoreticalOnly = "THEORETICAL_ONLY"
    case cancelled = "CANCELLED"

    var label: String {
        switch self {
        case .onTime: return "À l'heure"
        case .delayed: return "En retard"
        case .early: return "En avance"
        case .theoreticalOnly: return "Horaire théorique (GTFS)"
        case .cancelled: return "Supprimé"
        }
    }
}

struct DepartureComparison: Codable, Identifiable, Equatable {
    let id: String
    let lineRef: String
    let lineName: String
    let destinationName: String
    let routeColorHex: String
    let routeTextColorHex: String
    let aimedDepartureTimeFormatted: String
    let expectedDepartureTimeFormatted: String?
    let delayMinutes: Int
    let status: DepartureStatus
    let isRealTime: Bool
    let minutesUntilDeparture: Int
    let comparisonLabel: String
    var iconUrl: String?
    var isDelayIndeterminate: Bool = false
    var rawDelayMinutes: Int?
    var hasRealGtfsMatch: Bool = false
    var vehicleRef: String?
}

// MARK: - Web Scraper (?type=777) Models

struct IdelisWebStop: Codable, Identifiable, Equatable {
    var id: String { pole }
    let pole: String
    let name: String
}

struct IdelisWebDeparture: Codable, Equatable {
    let lineRef: String
    let lineName: String
    let linePictoUrl: String?
    let direction: String
    let stopQuai: String?
    let timeText: String
    let isRealTime: Bool
    let waitMinutes: Int?
}

struct NotServedEntry: Codable, Identifiable, Equatable {
    var id: String { "\(lineRef)_\(direction)" }
    let lineRef: String
    let lineName: String
    let linePictoUrl: String?
    let lineColorHex: String
    let direction: String
    let times: [String]
}

struct IdelisWebMonitoringResult: Codable, Equatable {
    let pole: String
    let departures: [IdelisWebDeparture]
    var alertMessage: String?
    var isStopNotServed: Bool = false
    var notServedMessage: String?
    var notServedEntries: [NotServedEntry] = []
}

struct IdelisWebTrafficAlert: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let description: String
    let affectedLines: [String]
    let affectedLinePictos: [String]
    let deviationLink: String?
    let publishedDate: String
}

// MARK: - SIRI & OpenData Models

struct SiriMonitoredStopVisit: Codable, Equatable {
    let lineRef: String
    let publishedLineName: String
    let destinationName: String
    let aimedDepartureTime: String
    let expectedDepartureTime: String
    let departureStatus: String
    var stopPointRef: String?
    var vehicleRef: String?
}

struct OfficialRouteGtfs: Codable, Equatable {
    let lineCode: String
    let descriptif: String
    let descriptifParSens: String?
    let terminus1: String?
    let terminus2: String?
    let colorHex: String
    let sens: Int
}

struct StopServing: Codable, Equatable {
    let timeo: Int
    let stopName: String
    let pole: String?
    let lineRef: String
    let direction: String
    let sens: Int
    let commune: String?
    let lat: Double
    let lon: Double
}

struct ParkAndRide: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let commune: String
    let capacity: Int
    let connectedLines: [String]
    var address: String?
    var isFreeWithTicket: Bool = true
}

struct IdeCycleStation: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let commune: String
    let totalCapacity: Int
    let availableBikes: Int
    let availableDocks: Int
    var address: String?
}

struct BusVehicle: Codable, Identifiable, Equatable {
    var id: String { vehicleId }
    let vehicleId: String
    let lineRef: String
    let lineName: String
    let destination: String
    let modelType: String
    let energyType: String
    var delayMinutes: Int = 0
    var speedKmh: Int = 0
    var lastStopPassed: String = ""
}

struct TrafficAlert: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let messageText: String
    let affectedLines: [String]
    let severity: String
    let publishedDate: String
    var affectedLinePictos: [String] = []
    var deviationLink: String?
}

enum IdelisPeriod: String, CaseIterable, Codable {
    case orange = "ORANGE"
    case bleue = "BLEUE"
    case grise = "GRISE"
    case verte = "VERTE"
    case blanche = "BLANCHE"

    var label: String {
        switch self {
        case .orange: return "Période Orange"
        case .bleue: return "Période Bleue"
        case .grise: return "Période Grise"
        case .verte: return "Période Verte"
        case .blanche: return "Période Blanche"
        }
    }

    var colorHex: String {
        switch self {
        case .orange: return "F57C00"
        case .bleue: return "0288D1"
        case .grise: return "757575"
        case .verte: return "388E3C"
        case .blanche: return "9E9E9E"
        }
    }

    var description: String {
        switch self {
        case .orange: return "Lundi au vendredi (scolaire)"
        case .bleue: return "Lundi au vendredi (non scolaire)"
        case .grise: return "Samedi"
        case .verte: return "Dimanche et jours fériés"
        case .blanche: return "Service adapté"
        }
    }
}

// MARK: - Route Stops Models

struct RouteStopItem: Identifiable, Equatable {
    var id: String { "\(sequenceIndex)_\(canonicalName)" }
    let stopName: String
    let canonicalName: String
    let sequenceIndex: Int
    var isTerminus: Bool = false
    var isStart: Bool = false
    var isCurrentStop: Bool = false
    var isPassedBeforeCurrent: Bool = false
    var connectingLines: [String] = []
    var commune: String?
    var arrivalTimeFormatted: String?
    var isArrivalRealTime: Bool = false
}

struct RouteLineDetail: Equatable {
    let lineCode: String
    let lineLabel: String
    let routeLongName: String
    let colorHex: String
    let textColorHex: String
    var iconUrl: String?
    let availableDirections: [String]
    let selectedDirection: String
    let terminusName: String
    let startName: String
    let totalStopsCount: Int
    let stops: [RouteStopItem]
    var isTerminusAtTop: Bool = false
    var quaiLabel: String?
    var waitMinutes: Int?
    var aimedTimeFormatted: String?
    var expectedTimeFormatted: String?
    var delayMinutes: Int = 0
    var departureStatus: DepartureStatus?
    var isRealTime: Bool = true
    var isDelayIndeterminate: Bool = false
    var rawDelayMinutes: Int?
    var stopsRemainingToTerminus: Int?
    var vehicleRef: String?
    var isLoadingStops: Bool = false
    var errorMessage: String?
}

struct GtfsSyncReport: Equatable {
    var stopsCount: Int = 0
    var routesCount: Int = 0
    var tripsCount: Int = 0
    var stopTimesCount: Int = 0
    var activePeriod: IdelisPeriod = .verte
    var detectedWorks: [String] = []
    var downloadedFiles: [String] = []
    var success: Bool = false
    var errorMessage: String?
    var sourceUsed: String = "Direct"
    var usedWaybackFallback: Bool = false
}

// MARK: - Default Seeder Data

enum IdelisDefaults {
    static let ovaligneLineCode = "OVALIGNE"
    static let ovaligneDisplayName = "Ovaligne"
    static let ovaligneColorHex = "005A2B"
    static let ovaligneTextColorHex = "FFFFFF"

    static let ovaligneExactAliases: Set<String> = [
        "OVALIGNE", "OVALIG", "OVAL", "OVA", "OV"
    ]

    static func stripLinePrefix(_ raw: String) -> String {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        for prefix in ["LIGNE ", "CHRONOBUS ", "TEMPORIS ", "NAVETTE "] {
            if clean.hasPrefix(prefix) {
                clean = String(clean.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return clean
    }

    static func isOvaligneLineCode(_ rawCode: String) -> Bool {
        let clean = stripLinePrefix(rawCode)
        if ovaligneExactAliases.contains(clean) { return true }
        return clean.range(of: #"^OVALIGNE[\s_-]*([AB])$"#, options: .regularExpression) != nil
    }

    static func isFebusLineCode(_ rawCode: String) -> Bool {
        let clean = stripLinePrefix(rawCode)
        return clean == "F" || clean == "FEBUS" || clean == "FÉBUS"
    }

    static func isCoxitisLineCode(_ rawCode: String) -> Bool {
        let clean = stripLinePrefix(rawCode)
        return clean == "COXI" || clean == "COX" || clean == "COXITIS" || clean == "NAVETTE" || clean == "NCV"
    }

    static func canonicalLineCode(_ rawCode: String) -> String {
        let clean = stripLinePrefix(rawCode)
        if isFebusLineCode(clean) { return "F" }
        if isCoxitisLineCode(clean) { return "COXI" }
        if isOvaligneLineCode(clean) { return ovaligneLineCode }
        return clean
    }

    static func lineCodeAliases(for raw: String) -> Set<String> {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let clean = stripLinePrefix(raw)
        var aliases: Set<String> = [upper, clean]
        if isFebusLineCode(clean) {
            aliases.formUnion(["F", "FÉBUS", "FEBUS"])
        } else if isCoxitisLineCode(clean) {
            aliases.formUnion(["COXI", "COX", "COXITIS", "NAVETTE", "NCV"])
        } else if isOvaligneLineCode(clean) {
            aliases.formUnion(ovaligneExactAliases)
            if let regex = try? NSRegularExpression(pattern: #"^OVALIGNE[\s_-]*([AB])$"#),
               let match = regex.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)),
               let letterRange = Range(match.range(at: 1), in: clean) {
                let letter = String(clean[letterRange])
                aliases.insert("OVALIGNE_\(letter)")
                aliases.insert("OVALIGNE \(letter)")
                aliases.insert("OVALIGNE-\(letter)")
            } else {
                aliases.formUnion(["OVALIGNE_A", "OVALIGNE_B", "OVALIGNE A", "OVALIGNE B"])
            }
        }
        return aliases
    }

    static let coxiOfficialIconUrl =
        "https://data.idelis.fr/api/explore/v2.1/catalog/datasets/liste-des-icones-des-lignes/files/d674800139c0f31475e198c21d359975"

    static let defaultInitialStop = GtfsStop(
        stopId: "WEB_Bosquet",
        stopName: "Pôle Bosquet",
        stopDesc: "Arrêt réseau idelis.fr (Pôle : Bosquet)",
        stopLat: 43.2995,
        stopLon: -0.3668,
        parentStation: "Bosquet"
    )

    static let initialStops: [GtfsStop] = [
        defaultInitialStop,
        GtfsStop(stopId: "ID_GARE", stopName: "Gare de Pau", stopDesc: "Correspondance SNCF • Lignes F, T1, 5, 9", stopLat: 43.2928, stopLon: -0.3705, parentStation: "Gare de Pau"),
        GtfsStop(stopId: "ID_HOPITAL", stopName: "Hôpital François Mitterrand", stopDesc: "Pôle Santé • Lignes F, T1", stopLat: 43.3256, stopLon: -0.3475, parentStation: "Hôpital F. Mitterrand"),
        GtfsStop(stopId: "ID_UNIV", stopName: "Université", stopDesc: "UPPA Avenue de l'Université • Lignes F, 10, 12", stopLat: 43.3152, stopLon: -0.3643, parentStation: "Université"),
        GtfsStop(stopId: "ID_VERDUN", stopName: "Place de Verdun", stopDesc: "Place Historique • Lignes T1, T2, COXI, 5", stopLat: 43.3012, stopLon: -0.3752, parentStation: "Place de Verdun"),
        GtfsStop(stopId: "ID_ESPAGNE", stopName: "Place d'Espagne", stopDesc: "Centre-ville • Lignes F, T2, T3", stopLat: 43.2982, stopLon: -0.3689, parentStation: "Place d'Espagne"),
        GtfsStop(stopId: "ID_LESCAR", stopName: "Lescar Soleil", stopDesc: "Centre Commercial • Lignes T1, T3, 7, 13", stopLat: 43.3241, stopLon: -0.4285, parentStation: "Lescar Soleil"),
        GtfsStop(stopId: "ID_LONS", stopName: "Lons Perlic", stopDesc: "Terminus Ouest • Lignes T2, T4", stopLat: 43.3187, stopLon: -0.3982, parentStation: "Lons Perlic"),
        GtfsStop(stopId: "ID_CATHERINE", stopName: "Catherine de Bourbon", stopDesc: "P+R Relais Nord • Lignes F, T1", stopLat: 43.3289, stopLon: -0.3541, parentStation: "Catherine de Bourbon"),
        GtfsStop(stopId: "ID_BILLERE", stopName: "Mairie de Billère", stopDesc: "Route de Bayonne • Ligne T1", stopLat: 43.3032, stopLon: -0.3951, parentStation: "Mairie de Billère")
    ]

    static let initialRoutes: [GtfsRoute] = [
        GtfsRoute(routeId: "F", routeShortName: "F", routeLongName: "Fébus", routeColor: "F18700", routeTextColor: "121212"),
        GtfsRoute(routeId: "T1", routeShortName: "T1", routeLongName: "Temporis T1", routeColor: "E30613", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "T2", routeShortName: "T2", routeLongName: "Temporis T2", routeColor: "00943C", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "T3", routeShortName: "T3", routeLongName: "Temporis T3", routeColor: "4A5DA8", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "T4", routeShortName: "T4", routeLongName: "Temporis T4", routeColor: "FFCC00", routeTextColor: "121212"),
        GtfsRoute(routeId: "5", routeShortName: "5", routeLongName: "Ligne 5", routeColor: "F193BD", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "6", routeShortName: "6", routeLongName: "Ligne 6", routeColor: "009BD9", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "7", routeShortName: "7", routeLongName: "Ligne 7", routeColor: "CF007F", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "9", routeShortName: "9", routeLongName: "Ligne 9", routeColor: "312783", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "10", routeShortName: "10", routeLongName: "Ligne 10", routeColor: "8EC89A", routeTextColor: "121212"),
        GtfsRoute(routeId: "12", routeShortName: "12", routeLongName: "Ligne 12", routeColor: "71B238", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "COXI", routeShortName: "COXI", routeLongName: "Coxitis", routeColor: "F39200", routeTextColor: "FFFFFF"),
        GtfsRoute(routeId: "OVALIGNE", routeShortName: "OVALIGNE", routeLongName: "Ovaligne", routeColor: "005A2B", routeTextColor: "FFFFFF")
    ]

    static func lineColorHex(for lineRef: String) -> String {
        let clean = stripLinePrefix(lineRef)
        if isOvaligneLineCode(clean) { return ovaligneColorHex }
        switch clean {
        case "F", "FÉBUS", "FEBUS": return "F18700"
        case "T1": return "E30613"
        case "T2": return "00943C"
        case "T3": return "4A5DA8"
        case "T4": return "FFCC00"
        case "5": return "F193BD"
        case "6": return "009BD9"
        case "7": return "CF007F"
        case "8": return "E30613"
        case "9": return "312783"
        case "10": return "8EC89A"
        case "11": return "009640"
        case "12": return "71B238"
        case "13": return "951B81"
        case "14": return "E6007E"
        case "15": return "009FE3"
        case "16": return "F39200"
        case "COXI", "COX", "COXITIS", "NAVETTE", "NCV": return "F39200"
        default: return "8C935D"
        }
    }

    static func contrastTextHex(for bgHex: String) -> String {
        let clean = bgHex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard clean.count == 6, let rgb = Int(clean, radix: 16) else { return "FFFFFF" }
        let r = Double((rgb >> 16) & 0xFF)
        let g = Double((rgb >> 8) & 0xFF)
        let b = Double(rgb & 0xFF)
        let luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        return luminance > 0.65 ? "121212" : "FFFFFF"
    }
}
