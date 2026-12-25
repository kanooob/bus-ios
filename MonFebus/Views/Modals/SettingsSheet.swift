import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @ObservedObject var viewModel: TransitBoardViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var isImportingBackup = false
    @State private var backupMessage: String?

    @State private var editWebUrl = ""
    @State private var editGtfsUrl = ""
    @State private var editSiriUrl = ""
    @State private var urlsSavedFeedback = false

    private var isDark: Bool { colorScheme == .dark }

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

                // 3. Mes Récaps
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
                            subtitle: "Sauvegarde JSON, API & réseau, à propos (v4.2.1)"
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
                    set: {
                        IdelisHaptics.selection()
                        viewModel.updateThemeMode($0)
                    }
                )) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.inline)
            }

            Section("Couleur principale") {
                HStack(spacing: 12) {
                    Circle()
                        .fill(IdelisPalette.primaryGreen)
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Couleur officielle Mon Fébus")
                            .font(IdelisFont.body(13.5, weight: .medium))
                        Text("#8C935D • Identité alignée avec Android")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
                }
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

                HStack {
                    Text("Dernière vérification trafic")
                    Spacer()
                    Text(formatTimestamp(viewModel.lastTrafficRefreshTimestamp, fallback: "Jamais vérifiée"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: viewModel.activePeriod.colorHex))
                            .frame(width: 8, height: 8)
                        Text(viewModel.activePeriod.label)
                            .foregroundStyle(Color(hex: viewModel.activePeriod.colorHex))
                            .fontWeight(.semibold)
                    }
                }

                HStack {
                    Text("Dernière synchronisation")
                    Spacer()
                    Text(formatTimestamp(viewModel.lastGtfsSyncTimestamp, fallback: "Jamais téléchargé"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    IdelisHaptics.lightImpact()
                    Task { await viewModel.syncGtfsNow() }
                } label: {
                    HStack {
                        Label("Synchroniser le GTFS maintenant", systemImage: "arrow.down.doc")
                        Spacer()
                        if viewModel.isGtfsSyncing {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(viewModel.isGtfsSyncing)

                if let report = viewModel.gtfsSyncReport {
                    Text(report.success
                         ? "GTFS synchronisé (\(report.downloadedFiles.count) fichiers • \(report.stopsCount) arrêts)"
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

            Section("Endpoints réseau & API") {
                NavigationLink {
                    networkConfigView
                } label: {
                    Label("Configurer les URLs (Idelis / GTFS / SIRI)", systemImage: "network")
                }
            }

            Section("À propos") {
                HStack(spacing: 14) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mon Fébus")
                            .font(IdelisFont.title(17, weight: .semibold))
                        Text("Version 4.2.1 (build 18)")
                            .font(IdelisFont.body(12))
                            .foregroundStyle(.secondary)
                        Text("Réseau Idelis — Pau Béarn Pyrénées")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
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
                            viewModel.recentStopIds = PreferencesManager.shared.recentStopIds
                            viewModel.themeMode = PreferencesManager.shared.themeMode
                            viewModel.inAppRefreshFrequency = PreferencesManager.shared.inAppRefreshFrequency
                            viewModel.gtfsSyncFrequency = PreferencesManager.shared.gtfsSyncFrequency
                            viewModel.trafficRefreshFrequency = PreferencesManager.shared.trafficRefreshFrequency
                            backupMessage = "Sauvegarde restaurée avec succès."
                            IdelisHaptics.notification(.success)
                        } catch {
                            backupMessage = "Fichier JSON invalide : \(error.localizedDescription)"
                            IdelisHaptics.notification(.error)
                        }
                    }
                }
            case .failure(let err):
                backupMessage = err.localizedDescription
            }
        }
    }

    private var networkConfigView: some View {
        Form {
            Section("URL de suivi temps réel (?type=777)") {
                TextField("URL Web Idelis", text: $editWebUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            Section("URL d'archive GTFS") {
                TextField("URL GTFS", text: $editGtfsUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            Section("URL SOAP SIRI (fallback)") {
                TextField("URL SIRI", text: $editSiriUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }

            Section {
                Button {
                    viewModel.saveAdvancedSettings(
                        webUrl: editWebUrl,
                        gtfsUrl: editGtfsUrl,
                        siriUrl: editSiriUrl
                    )
                    urlsSavedFeedback = true
                    IdelisHaptics.notification(.success)
                } label: {
                    Label("Enregistrer les URLs", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(IdelisPalette.primaryGreen)
                }

                Button(role: .destructive) {
                    viewModel.resetAdvancedUrlsToDefault()
                    editWebUrl = viewModel.webMonitoringUrl
                    editGtfsUrl = viewModel.gtfsZipUrl
                    editSiriUrl = viewModel.siriSoapUrl
                    urlsSavedFeedback = false
                } label: {
                    Label("Réinitialiser par défaut", systemImage: "arrow.counterclockwise")
                }

                if urlsSavedFeedback {
                    Text("Paramètres réseau enregistrés.")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
        .navigationTitle("Réseau & API")
        .onAppear {
            editWebUrl = viewModel.webMonitoringUrl
            editGtfsUrl = viewModel.gtfsZipUrl
            editSiriUrl = viewModel.siriSoapUrl
            urlsSavedFeedback = false
        }
    }

    private func formatTimestamp(_ ts: TimeInterval, fallback: String) -> String {
        guard ts > 0 else { return fallback }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd/MM/yyyy 'à' HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: ts))
    }
}
