import SwiftUI

struct DepartureRowView: View {
    let departure: DepartureComparison
    var onTap: (() -> Void)?

    private var timing: IdelisDisplayFormatter.FormattedDepartureTiming {
        IdelisDisplayFormatter.resolveDepartureTiming(departure: departure)
    }

    private var lineLabel: String {
        IdelisDisplayFormatter.formatLineLabel(departure.lineRef)
    }

    private var destinationParts: IdelisDisplayFormatter.FormattedDestination {
        IdelisDisplayFormatter.formatDestinationParts(departure.destinationName)
    }

    private var isImminent: Bool {
        departure.isRealTime && departure.minutesUntilDeparture <= 1
    }

    private var punctualityColor: Color {
        if !departure.isRealTime { return IdelisThemeColors.statusTheoretical }
        if timing.effectiveDelayMinutes > 0 { return IdelisThemeColors.statusDelayed }
        if timing.effectiveDelayMinutes < 0 { return IdelisThemeColors.statusEarly }
        return IdelisThemeColors.statusGreen
    }

    var body: some View {
        Button {
            onTap?()
        } label: {
            HStack(spacing: 12) {
                LineIconBadge(
                    lineRef: departure.lineRef,
                    iconUrl: departure.iconUrl,
                    routeColorHex: departure.routeColorHex,
                    routeTextColorHex: departure.routeTextColorHex,
                    size: 46
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(lineLabel)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        Text(destinationParts.destination)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let quai = destinationParts.quai {
                            Text("(\(quai))")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        if departure.isRealTime {
                            Circle()
                                .fill(isImminent ? IdelisThemeColors.statusDelayed : IdelisThemeColors.statusGreen)
                                .frame(width: 6, height: 6)
                        }
                        Text(timing.waitTimeText)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isImminent ? IdelisThemeColors.statusDelayed : .primary)
                            .lineLimit(1)
                    }

                    Text("\(timing.arrivalLabelText) • \(timing.punctualityText)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(punctualityColor)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
