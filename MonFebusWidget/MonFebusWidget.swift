import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Interactive Widget Intents (iOS 17+)

struct RefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Actualiser les prochains bus"

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct CycleFavoriteStopIntent: AppIntent {
    static var title: LocalizedStringResource = "Changer d'arrêt favori"

    func perform() async throws -> some IntentResult {
        let prefs = PreferencesManager.shared
        let favIds = Array(prefs.favoriteStopIds)
        let saved = prefs.savedStops
        let favStops = saved.filter { favIds.contains($0.stopId) }
        if !favStops.isEmpty {
            let current = prefs.widgetSelectedStop
            if let idx = favStops.firstIndex(where: { $0.stopId == current.stopId }) {
                let next = favStops[(idx + 1) % favStops.count]
                prefs.widgetSelectedStop = next
            } else {
                prefs.widgetSelectedStop = favStops[0]
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Timeline Entry & Provider

struct BusWidgetEntry: TimelineEntry {
    let date: Date
    let stop: GtfsStop
    let departures: [DepartureComparison]
    let statusMessage: String?
}

struct BusWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BusWidgetEntry {
        BusWidgetEntry(
            date: Date(),
            stop: IdelisDefaults.defaultInitialStop,
            departures: [
                DepartureComparison(
                    id: "sample_1",
                    lineRef: "F",
                    lineName: "Fébus",
                    destinationName: "Hôpital F. Mitterrand",
                    routeColorHex: "F18700",
                    routeTextColorHex: "121212",
                    aimedDepartureTimeFormatted: "14:25",
                    expectedDepartureTimeFormatted: "14:25",
                    delayMinutes: 0,
                    status: .onTime,
                    isRealTime: true,
                    minutesUntilDeparture: 2,
                    comparisonLabel: "Temps réel"
                ),
                DepartureComparison(
                    id: "sample_2",
                    lineRef: "T1",
                    lineName: "Ligne T1",
                    destinationName: "Cité Multimédia",
                    routeColorHex: "E30613",
                    routeTextColorHex: "FFFFFF",
                    aimedDepartureTimeFormatted: "14:31",
                    expectedDepartureTimeFormatted: "14:31",
                    delayMinutes: 0,
                    status: .onTime,
                    isRealTime: true,
                    minutesUntilDeparture: 8,
                    comparisonLabel: "Temps réel"
                )
            ],
            statusMessage: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (BusWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BusWidgetEntry>) -> Void) {
        let prefs = PreferencesManager.shared
        let stop = prefs.widgetSelectedStop
        let pole = stop.parentStation ?? stop.stopName.replacingOccurrences(of: "Pôle ", with: "")
        let refreshMinutes = max(5, prefs.widgetRefreshFrequency.intervalMinutes)

        Task {
            let entry: BusWidgetEntry
            do {
                let result = try await IdelisWebScraperService.shared.getStopMonitoring(poleName: pole)
                let comparisons = IdelisWebScraperService.shared.convertToDepartureComparisons(result.departures, poleName: pole)
                    .sorted { $0.minutesUntilDeparture < $1.minutesUntilDeparture }
                entry = BusWidgetEntry(
                    date: Date(),
                    stop: stop,
                    departures: comparisons,
                    statusMessage: comparisons.isEmpty ? "Aucun passage imminent" : nil
                )
            } catch {
                entry = BusWidgetEntry(
                    date: Date(),
                    stop: stop,
                    departures: [],
                    statusMessage: "Hors ligne"
                )
            }

            let nextUpdate = Calendar.current.date(byAdding: .minute, value: refreshMinutes, to: Date()) ?? Date().addingTimeInterval(900)
            let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
            completion(timeline)
        }
    }
}

// MARK: - Widget View

struct MonFebusWidgetEntryView: View {
    var entry: BusWidgetEntry
    @Environment(\.widgetFamily) var family

    private var maxRows: Int {
        switch family {
        case .systemSmall: return 2
        case .systemMedium: return 3
        case .systemLarge: return 6
        default: return 3
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(intent: CycleFavoriteStopIntent()) {
                    HStack(spacing: 4) {
                        Image(systemName: "bus.fill")
                            .font(.caption2)
                            .foregroundStyle(IdelisThemeColors.primaryGreen)
                        Text(entry.stop.stopName)
                            .font(.caption.bold())
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button(intent: RefreshWidgetIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            if entry.departures.isEmpty {
                Spacer()
                Text(entry.statusMessage ?? "Aucun passage")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ForEach(entry.departures.prefix(maxRows)) { dep in
                    widgetDepartureRow(dep)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .widgetURL(URL(string: "monfebus://stop/\(entry.stop.stopId)"))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func widgetDepartureRow(_ dep: DepartureComparison) -> some View {
        let isImminent = dep.isRealTime && dep.minutesUntilDeparture <= 1
        let timing = IdelisDisplayFormatter.resolveDepartureTiming(departure: dep)
        return HStack(spacing: 8) {
            Text(dep.lineRef.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: dep.routeTextColorHex))
                .frame(width: 28, height: 22)
                .background(Color(hex: dep.routeColorHex))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            if family != .systemSmall {
                Text(IdelisDisplayFormatter.formatDestinationParts(dep.destinationName).destination)
                    .font(.caption)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer()
            }

            Text(timing.waitTimeText)
                .font(.caption.bold())
                .foregroundStyle(isImminent ? IdelisThemeColors.statusDelayed : .primary)
                .lineLimit(1)
        }
    }
}

@main
struct MonFebusWidget: Widget {
    let kind: String = "MonFebusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BusWidgetProvider()) { entry in
            MonFebusWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Prochains Bus Idelis")
        .description("Horaires des prochains départs de bus Idelis pour un arrêt choisi.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
