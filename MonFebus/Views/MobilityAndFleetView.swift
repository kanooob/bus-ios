import SwiftUI

struct MobilityAndFleetView: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSection = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedSection) {
                    Text("Vélos IdeCycle").tag(0)
                    Text("Parkings P+R").tag(1)
                    Text("Parc Bus").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()

                if viewModel.isMobilityLoading {
                    ProgressView("Chargement des données Open Data Idelis...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        if selectedSection == 0 {
                            ForEach(viewModel.ideCycleStations) { station in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(station.name).font(.headline)
                                        Text(station.commune).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing) {
                                        Text("\(station.availableBikes) vélo(s)")
                                            .font(.subheadline.bold())
                                            .foregroundStyle(IdelisThemeColors.statusGreen)
                                        Text("\(station.availableDocks) place(s)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else if selectedSection == 1 {
                            ForEach(viewModel.parkAndRides) { pr in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(pr.name).font(.headline)
                                        Spacer()
                                        Text("\(pr.capacity) places")
                                            .font(.caption.bold())
                                            .foregroundStyle(IdelisThemeColors.primaryGreen)
                                    }
                                    Text(pr.commune).font(.caption).foregroundStyle(.secondary)
                                    if !pr.connectedLines.isEmpty {
                                        Text("Lignes : \(pr.connectedLines.joined(separator: ", "))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else {
                            ForEach(viewModel.fleetVehicles) { bus in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("N° \(bus.vehicleId)").font(.headline)
                                        Text(bus.modelType).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(bus.energyType)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(IdelisThemeColors.primaryGreen.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Mobilité & Parc Idelis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
