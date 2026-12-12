import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isImportingBackup = false
    @State private var backupMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Apparence") {
                    Picker("Thème", selection: Binding(
                        get: { viewModel.themeMode },
                        set: { viewModel.updateThemeMode($0) }
                    )) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }

                Section("Actualisation") {
                    Picker("Fréquence dans l'app", selection: Binding(
                        get: { viewModel.inAppRefreshFrequency },
                        set: { viewModel.updateInAppRefresh($0) }
                    )) {
                        ForEach(InAppRefreshFrequency.allCases) { freq in
                            Text(freq.label).tag(freq)
                        }
                    }

                    Picker("Fréquence du widget", selection: Binding(
                        get: { viewModel.widgetRefreshFrequency },
                        set: { viewModel.updateWidgetRefresh($0) }
                    )) {
                        ForEach(WidgetRefreshFrequency.allCases) { freq in
                            Text(freq.label).tag(freq)
                        }
                    }
                }

                Section("Widget écran d'accueil") {
                    Toggle("Suivre l'arrêt le plus proche (GPS)", isOn: Binding(
                        get: { PreferencesManager.shared.widgetUseNearestStop },
                        set: { viewModel.setWidgetStop(PreferencesManager.shared.widgetSelectedStop, useNearest: $0) }
                    ))

                    Picker("Arrêt du widget", selection: Binding(
                        get: { PreferencesManager.shared.widgetSelectedStop },
                        set: { viewModel.setWidgetStop($0, useNearest: false) }
                    )) {
                        ForEach(viewModel.allStops) { stop in
                            Text(stop.stopName).tag(stop)
                        }
                    }
                }

                Section("Notifications & Info Trafic") {
                    Toggle("Alertes info trafic", isOn: Binding(
                        get: { viewModel.trafficNotificationsEnabled },
                        set: { enabled in
                            viewModel.trafficNotificationsEnabled = enabled
                            PreferencesManager.shared.trafficNotificationsEnabled = enabled
                            if enabled {
                                Task { _ = await NotificationManager.shared.requestAuthorization() }
                            }
                        }
                    ))
                }

                Section("Base GTFS & Période") {
                    HStack {
                        Text("Période active")
                        Spacer()
                        Text(viewModel.activePeriod.label)
                            .foregroundStyle(Color(hex: viewModel.activePeriod.colorHex))
                            .fontWeight(.semibold)
                    }

                    Button {
                        Task { await viewModel.syncGtfsNow() }
                    } label: {
                        HStack {
                            Text("Synchroniser le GTFS maintenant")
                            Spacer()
                            if viewModel.isGtfsSyncing {
                                ProgressView().controlSize(.small)
                            }
                        }
                    }

                    if let report = viewModel.gtfsSyncReport {
                        Text(report.success
                             ? "GTFS synchronisé (\(report.downloadedFiles.count) fichiers)"
                             : "Erreur : \(report.errorMessage ?? "inconnue")")
                            .font(.caption)
                            .foregroundStyle(report.success ? .green : .red)
                    }
                }

                Section("Sauvegarde JSON") {
                    if let data = PreferencesManager.shared.exportBackupJSON(),
                       let jsonStr = String(data: data, encoding: .utf8) {
                        ShareLink(
                            item: jsonStr,
                            preview: SharePreview("mon-febus-backup.json")
                        ) {
                            Label("Exporter les préférences (JSON)", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button {
                        isImportingBackup = true
                    } label: {
                        Label("Importer une sauvegarde (JSON)", systemImage: "square.and.arrow.down")
                    }

                    if let backupMessage {
                        Text(backupMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("À propos") {
                    HStack {
                        Text("Application")
                        Spacer()
                        Text("Mon Fébus iOS")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Réseau")
                        Spacer()
                        Text("Idelis (Pau Béarn Pyrénées)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Paramètres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $isImportingBackup,
                allowedContentTypes: [UTType.json]
            ) { result in
                switch result {
                case .success(let url):
                    if url.startAccessingSecurityScopedResource() {
                        defer { url.stopAccessingSecurityScopedResource() }
                        if let data = try? Data(contentsOf: url) {
                            do {
                                try PreferencesManager.shared.importBackupJSON(data)
                                viewModel.allStops = PreferencesManager.shared.savedStops
                                viewModel.favoriteStopIds = PreferencesManager.shared.favoriteStopIds
                                viewModel.themeMode = PreferencesManager.shared.themeMode
                                backupMessage = "Sauvegarde restaurée avec succès."
                            } catch {
                                backupMessage = "Fichier JSON invalide : \(error.localizedDescription)"
                            }
                        }
                    }
                case .failure(let err):
                    backupMessage = err.localizedDescription
                }
            }
        }
    }
}
