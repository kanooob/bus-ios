import SwiftUI

struct RouteStopsSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let detail = viewModel.selectedRouteDetail {
                    VStack(spacing: 0) {
                        headerCard(detail)

                        if detail.availableDirections.count > 1 {
                            Picker("Direction", selection: Binding(
                                get: { detail.selectedDirection },
                                set: { viewModel.switchRouteDirection($0) }
                            )) {
                                ForEach(detail.availableDirections, id: \.self) { dir in
                                    Text(dir).tag(dir)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }

                        if detail.stops.isEmpty {
                            ContentUnavailableView(
                                "Itinéraire indisponible",
                                systemImage: "map",
                                description: Text("Les arrêts de cette ligne n'ont pas encore été synchronisés.")
                            )
                        } else {
                            List(detail.stops) { stopItem in
                                stopTimelineRow(stopItem, colorHex: detail.colorHex)
                            }
                            .listStyle(.plain)
                        }
                    }
                } else {
                    ProgressView("Chargement de l'itinéraire...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Itinéraire de la ligne")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") {
                        viewModel.closeRouteDetail()
                        dismiss()
                    }
                }
            }
        }
    }

    private func headerCard(_ detail: RouteLineDetail) -> some View {
        HStack(spacing: 12) {
            LineIconBadge(
                lineRef: detail.lineCode,
                iconUrl: detail.iconUrl,
                routeColorHex: detail.colorHex,
                routeTextColorHex: detail.textColorHex,
                size: 48
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(detail.lineLabel)
                    .font(IdelisFont.title(17, weight: .semibold))
                Text("Direction \(detail.terminusName)")
                    .font(IdelisFont.body(13.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let remaining = detail.stopsRemainingToTerminus {
                    Text("\(remaining) arrêt(s) jusqu'au terminus")
                        .font(IdelisFont.label(12, weight: .semibold))
                        .foregroundStyle(IdelisPalette.primaryGreen)
                }
            }
            Spacer()
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
    }

    private func stopTimelineRow(_ item: RouteStopItem, colorHex: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(item.isCurrentStop ? Color(hex: colorHex) : (item.isPassedBeforeCurrent ? Color.gray.opacity(0.4) : Color(hex: colorHex).opacity(0.25)))
                    .frame(width: item.isCurrentStop ? 16 : 12, height: item.isCurrentStop ? 16 : 12)
                if item.isCurrentStop {
                    Circle()
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: 10, height: 10)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.stopName)
                    .font(.body.weight(item.isCurrentStop ? .bold : .regular))
                    .foregroundStyle(item.isPassedBeforeCurrent ? .secondary : .primary)
                if let commune = item.commune, !commune.isEmpty {
                    Text(commune)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            if item.isCurrentStop {
                Text("Votre arrêt")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: colorHex).opacity(0.18))
                    .foregroundStyle(Color(hex: colorHex))
                    .clipShape(Capsule())
            } else if item.isTerminus {
                Text("Terminus")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
