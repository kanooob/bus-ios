import SwiftUI

struct TrafficInfoSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if viewModel.isTrafficLoading {
                    HStack {
                        ProgressView()
                        Text("Chargement des infos trafic...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 12)
                }

                if let err = viewModel.trafficErrorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if viewModel.trafficAlerts.isEmpty && !viewModel.isTrafficLoading {
                    ContentUnavailableView(
                        "Aucune perturbation",
                        systemImage: "checkmark.seal.fill",
                        description: Text("Le trafic du réseau Idelis semble normal actuellement.")
                    )
                } else {
                    ForEach(viewModel.trafficAlerts) { alert in
                        VStack(alignment: .leading, spacing: 8) {
                            if !alert.affectedLines.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(alert.affectedLines, id: \.self) { line in
                                            let hex = IdelisDefaults.lineColorHex(for: line)
                                            let txtHex = IdelisDefaults.contrastTextHex(for: hex)
                                            Text(line)
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Color(hex: hex))
                                                .foregroundStyle(Color(hex: txtHex))
                                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        }
                                    }
                                }
                            }

                            Text(alert.title)
                                .font(.headline)

                            if !alert.publishedDate.isEmpty {
                                Text(alert.publishedDate)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if !alert.messageText.isEmpty {
                                Text(alert.messageText)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            if let link = alert.deviationLink, let url = URL(string: link) {
                                Link(destination: url) {
                                    Label("Voir le plan / la déviation", systemImage: "arrow.up.right.square")
                                        .font(.caption.bold())
                                        .foregroundStyle(IdelisThemeColors.primaryGreen)
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .refreshable {
                await viewModel.refreshTrafficAlerts(notifyIfNew: false)
            }
            .navigationTitle("Info Trafic Idelis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await viewModel.refreshTrafficAlerts(notifyIfNew: false) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }
}
