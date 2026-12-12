import SwiftUI

struct TransitBoardView: View {
    @ObservedObject var viewModel: TransitBoardViewModel

    @State private var isStopPickerOpen = false
    @State private var isTrafficInfoOpen = false
    @State private var isSettingsOpen = false
    @State private var isMobilityOpen = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topBar

                if viewModel.isDeparturesLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(IdelisThemeColors.primaryGreen)
                }

                lineFilterStrip

                departuresList
            }
            .background(Color(.systemBackground))
            .navigationBarHidden(true)
            .sheet(isPresented: $isStopPickerOpen) {
                StopPickerSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $isTrafficInfoOpen) {
                TrafficInfoSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $isSettingsOpen) {
                SettingsSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $isMobilityOpen) {
                MobilityAndFleetView(viewModel: viewModel)
            }
            .sheet(item: $viewModel.selectedDepartureForRouteDetail) { _ in
                RouteStopsSheet(viewModel: viewModel)
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    isStopPickerOpen = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundStyle(IdelisThemeColors.primaryGreen)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(viewModel.selectedStop.stopName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if !viewModel.lastUpdatedFormatted.isEmpty {
                                Text("MàJ \(viewModel.lastUpdatedFormatted) • \(countdownLabel)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Image(systemName: "chevron.down")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    isMobilityOpen = true
                    Task { await viewModel.loadMobilityData() }
                } label: {
                    Image(systemName: "bicycle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                }

                Button {
                    isTrafficInfoOpen = true
                    viewModel.markTrafficAlertsAsRead()
                    Task { await viewModel.refreshTrafficAlerts(notifyIfNew: false) }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(viewModel.unreadTrafficAlertCount > 0 ? IdelisThemeColors.statusDelayed : .primary)
                            .frame(width: 36, height: 36)

                        if viewModel.unreadTrafficAlertCount > 0 {
                            Text("\(viewModel.unreadTrafficAlertCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(IdelisThemeColors.statusDelayed)
                                .clipShape(Capsule())
                        }
                    }
                }

                Button {
                    isSettingsOpen = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()
        }
    }

    private var countdownLabel: String {
        if viewModel.inAppRefreshFrequency == .onOpenOrStopChange {
            return "Manuel"
        }
        return "\(viewModel.secondsUntilRefresh)s"
    }

    // MARK: - Line Filter Strip

    @ViewBuilder
    private var lineFilterStrip: some View {
        if !viewModel.availableLines.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "Toutes", isSelected: viewModel.selectedLineFilter == nil) {
                        viewModel.selectLineFilter(nil)
                    }
                    ForEach(viewModel.availableLines, id: \.self) { line in
                        filterChip(
                            title: IdelisDisplayFormatter.formatLineLabel(line),
                            isSelected: viewModel.selectedLineFilter?.caseInsensitiveCompare(line) == .orderedSame
                        ) {
                            viewModel.selectLineFilter(line)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            Divider()
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? IdelisThemeColors.primaryGreen : Color(.secondarySystemBackground))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Departures List

    private var departuresList: some View {
        List {
            if let errorMsg = viewModel.departuresErrorMessage {
                errorBanner(errorMsg)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
            }

            if viewModel.isStopNotServed || !viewModel.notServedEntries.isEmpty {
                notServedCard
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            if viewModel.filteredDepartures.isEmpty && !viewModel.isDeparturesLoading && !viewModel.isStopNotServed {
                emptyStateView
                    .listRowSeparator(.hidden)
            } else {
                ForEach(viewModel.filteredDepartures) { departure in
                    DepartureRowView(departure: departure) {
                        viewModel.openRouteDetail(for: departure)
                    }
                    .listRowInsets(EdgeInsets())
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await viewModel.refreshDepartures()
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Réessayer") {
                Task { await viewModel.refreshDepartures() }
            }
            .font(.caption.bold())
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var notServedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .foregroundStyle(.orange)
                Text(viewModel.notServedMessage ?? "Arrêt partiellement non desservi")
                    .font(.subheadline.bold())
            }
            ForEach(viewModel.notServedEntries) { entry in
                HStack {
                    Text("\(entry.lineName) → \(entry.direction)")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(entry.times.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "bus")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text("Aucun passage imminent")
                .font(.headline)
            Text("Tirez vers le bas pour actualiser ou changez d'arrêt.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}
