import SwiftUI

struct DepartureRowView: View {
    let departure: DepartureComparison
    @Environment(\.colorScheme) private var colorScheme
    var onTap: (() -> Void)?

    private var isDark: Bool { colorScheme == .dark }

    private var timing: IdelisDisplayFormatter.FormattedDepartureTiming {
        IdelisDisplayFormatter.resolveDepartureTiming(departure: departure)
    }

    private var lineLabel: String {
        IdelisDisplayFormatter.formatLineLabel(departure.lineRef)
    }

    private var destinationParts: IdelisDisplayFormatter.FormattedDestination {
        IdelisDisplayFormatter.formatDestinationParts(departure.destinationName)
    }

    private var lineNameColor: Color {
        isDark ? .white : Color(hex: "111827")
    }

    private var destinationColor: Color {
        isDark ? Color(hex: "D1D5DB") : Color(hex: "334155")
    }

    private var quaiColor: Color {
        isDark ? Color(hex: "94A3B8") : Color(hex: "64748B")
    }

    private var arrivalTimeColor: Color {
        isDark ? Color(hex: "E2E8F0") : Color(hex: "475569")
    }

    private var isImminent: Bool {
        departure.isRealTime && departure.minutesUntilDeparture <= 1
    }

    private var mainTimeColor: Color {
        if isImminent {
            return isDark ? IdelisPalette.statusDelayedDark : IdelisPalette.statusDelayed
        }
        return lineNameColor
    }

    private var subStatusColor: Color {
        if !departure.isRealTime {
            return isDark ? IdelisPalette.statusTheoreticalDark : IdelisPalette.statusTheoretical
        }
        if departure.isDelayIndeterminate || !departure.hasRealGtfsMatch {
            return isDark ? IdelisPalette.statusTheoreticalDark : IdelisPalette.statusTheoretical
        }
        if timing.effectiveDelayMinutes > 0 {
            return isDark ? IdelisPalette.statusDelayedDark : IdelisPalette.statusDelayed
        }
        if timing.effectiveDelayMinutes < 0 {
            return isDark ? IdelisPalette.statusEarlyDark : IdelisPalette.statusEarly
        }
        return isDark ? IdelisPalette.statusGreenDark : IdelisPalette.statusGreen
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                onTap?()
            } label: {
                HStack(spacing: 12) {
                    // 1. Badge officiel squircle 46x46
                    LineIconBadge(
                        lineRef: departure.lineRef,
                        iconUrl: departure.iconUrl,
                        routeColorHex: departure.routeColorHex,
                        routeTextColorHex: departure.routeTextColorHex,
                        size: 46
                    )

                    // 2. Colonne centrale : "Ligne • Quai X" en haut, destination seule en bas
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 0) {
                            Text(lineLabel)
                                .font(IdelisFont.title(16, weight: .semibold))
                                .foregroundStyle(lineNameColor)
                            if let quai = destinationParts.quai {
                                Text(" • \(quai)")
                                    .font(IdelisFont.body(13.5, weight: .medium))
                                    .foregroundStyle(quaiColor)
                            }
                        }
                        .lineLimit(1)

                        Text(destinationParts.destination)
                            .font(IdelisFont.body(14, weight: .regular))
                            .foregroundStyle(destinationColor)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // 3. Colonne droite (3 lignes : attente, horaire estimé/prévu, ponctualité)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(timing.waitTimeText)
                            .font(IdelisFont.title(16, weight: .semibold))
                            .foregroundStyle(mainTimeColor)
                            .lineLimit(1)

                        Text(timing.arrivalLabelText)
                            .font(IdelisFont.body(12, weight: .regular))
                            .foregroundStyle(arrivalTimeColor)
                            .lineLimit(1)

                        Text(timing.punctualityText)
                            .font(IdelisFont.body(12, weight: .medium))
                            .foregroundStyle(subStatusColor)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 68, alignment: .trailing)

                    if onTap != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isDark ? Color(hex: "9CA3AF") : Color(hex: "6B7280"))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 76)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilitySummary)

            Rectangle()
                .fill(IdelisPalette.divider(dark: isDark))
                .frame(height: 1)
        }
    }

    private var accessibilitySummary: String {
        var parts = ["\(lineLabel), direction \(destinationParts.destination)"]
        if let quai = destinationParts.quai {
            parts.append(quai)
        }
        parts.append(timing.waitTimeText)
        parts.append(timing.arrivalLabelText)
        parts.append(timing.punctualityText)
        return parts.joined(separator: ", ")
    }
}
