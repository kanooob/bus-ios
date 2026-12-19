import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isImportingBackup = false
    @State private var backupMessage: String?

    var body: some View {
        NavigationStack {
            List {
                // 1. Apparence
                Section {
                    NavigationLink {
                        appearanceView
                    } label: {
                        categoryRow(
                            icon: "paintpalette.fill",
                            color: IdelisPalette.primaryGreen,
                            title: "Apparence",
                            subtitle: "Thème \(viewModel.themeMode.label)"
                        )
                    }
                }

                // 2. Données et actualisation
                Section {
                    NavigationLink {
                        dataAndRefreshView
                    } label: {
                        categoryRow(
                            icon: "arrow.triangle.2.circlepath",
                            color: IdelisPalette.idelisT1Blue,
                            title: "Données et actualisation",
                            subtitle: viewModel.inAppRefreshFrequency.label
                        )
                    }
                }

                // 3. Mes Récaps (nouvelle fonctionnalité bus-main 4.2.0)
                Section {
                    NavigationLink {
                        recapsView
                    } label: {
                        categoryRow(
                            icon: "sparkles",
                            color: IdelisPalette.idelisGold,
                            title: "Mes Récaps",
                            subtitle: "Bilan \(viewModel.currentYear) • \(viewModel.currentYearOpeningsCount) ouverture(s)"
                        )
                    }
                }

                // 4. Avancé
                Section {
                    NavigationLink {
                        advancedView
                    } label: {
                        categoryRow(
                            icon: "slider.horizontal.3",
                            color: .gray,
                            title: "Avancé",
                            subtitle: "Sauvegarde JSON, à propos (v4.2.0)"
                        )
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
        }
    }

    private func categoryRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.16))
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(IdelisFont.title(15.5, weight: .semibold))
                Text(subtitle)
                    .font(IdelisFont.body(12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Subpages

    private var appearanceView: some View {
        Form {
            Section("Thème") {
                Picker("Apparence", selection: Binding(
                    get: { viewModel.themeMode },
                    set: { viewModel.updateThemeMode($0) }
                )) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.inline)
            }
        }
        .navigationTitle("Apparence")
    }

    private var dataAndRefreshView: some View {
        Form {
            Section("Actualisation") {
                Picker("Fréquence dans l'application", selection: Binding(
                    get: { viewModel.inAppRefreshFrequency },
                    set: { viewModel.updateInAppRefresh($0) }
                )) {
                    ForEach(InAppRefreshFrequency.allCases) { freq in
                        Text(freq.label).tag(freq)
                    }
                }

                Picker("Actualisation de l'info trafic", selection: Binding(
                    get: { viewModel.trafficRefreshFrequency },
                    set: { viewModel.updateTrafficRefreshFrequency($0) }
                )) {
                    ForEach(TrafficRefreshFrequency.allCases) { freq in
                        Text(freq.label).tag(freq)
                    }
                }
            }

            Section("Horaires (GTFS)") {
                Picker("Mise à jour des horaires (GTFS)", selection: Binding(
                    get: { viewModel.gtfsSyncFrequency },
                    set: { viewModel.updateGtfsSyncFrequency($0) }
                )) {
                    ForEach(GtfsSyncFrequency.allCases) { freq in
                        Text(freq.label).tag(freq)
                    }
                }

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
        }
        .navigationTitle("Données et actualisation")
    }

    private var recapsView: some View {
        List {
            ForEach(viewModel.recapIndexItems) { item in
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        viewModel.openYearlyRecap(item.year)
                    }
                } label: {
                    HStack(spacing: 12) {
                        if let fav = item.favoriteLine {
                            LineIconBadge(
                                lineRef: fav.lineRef,
                                iconUrl: fav.iconUrl,
                                routeColorHex: fav.colorHex,
                                routeTextColorHex: fav.textColorHex,
                                size: 42
                            )
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(IdelisPalette.idelisGold.opacity(0.2))
                                    .frame(width: 42, height: 42)
                                Image(systemName: "sparkles")
                                    .foregroundStyle(IdelisPalette.idelisGold)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Récap \(item.year)")
                                .font(IdelisFont.title(16, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("\(item.totalOpenings) ouverture(s) • \(item.favoriteStopName ?? "Aucun arrêt")")
                                .font(IdelisFont.body(12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text("Ouvrir")
                            .font(IdelisFont.label(12, weight: .bold))
                            .foregroundStyle(IdelisPalette.primaryGreen)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Mes Récaps")
        .onAppear { viewModel.refreshRecapState() }
    }

    private var advancedView: some View {
        Form {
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
                    Text("Version")
                    Spacer()
                    Text("4.2.0 (build 17)")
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
        .navigationTitle("Avancé")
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
