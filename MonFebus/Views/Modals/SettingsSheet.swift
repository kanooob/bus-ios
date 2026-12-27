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

                // 2. Actualisation & horaires (uniquement les options actives sur iOS)
                Section {
                    NavigationLink {
                        dataAndRefreshView
                    } label: {
                        categoryRow(
                            icon: "arrow.triangle.2.circlepath",
                            color: IdelisPalette.idelisT1Blue,
                            title: "Actualisation et horaires",
                            subtitle: viewModel.inAppRefreshFrequency.label
                        )
                    }
                }

                // 3. Mes Récaps (Wrapped)
                Section {
                    NavigationLink {
                        recapsView
                    } label: {
                        categoryRow(
                            icon: "sparkles",
                            color: IdelisPalette.idelisGold,
                            title: "Mes Récaps",
                            subtitle: "Bilan \(String(viewModel.currentYear)) • \(viewModel.currentYearOpeningsCount) ouverture(s)"
                        )
                    }
                }

                // 4. Avancé & à propos
                Section {
                    NavigationLink {
                        advancedView
                    } label: {
                        categoryRow(
                            icon: "slider.horizontal.3",
                            color: .gray,
                            title: "Avancé",
                            subtitle: "Sauvegarde JSON, URLs API, à propos"
                        )
                    }
                }

                // 5. Note claire sur les spécificités iOS
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                        Text("Cette version iOS fonctionne sans widget écran d'accueil, sans notifications d'arrière-plan ni mise à jour automatique. Les passages, l'info trafic et la période active sont actualisés directement dans l'application.")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("Spécificités iOS")
                }
            }
            .navigationTitle("Paramètres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        IdelisHaptics.lightImpact()
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Retour")
                        }
                    }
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
        }
        .navigationTitle("Apparence")
    }

    private var dataAndRefreshView: some View {
        Form {
            Section {
                Picker("Fréquence dans l'app", selection: Binding(
                    get: { viewModel.inAppRefreshFrequency },
                    set: { viewModel.updateInAppRefresh($0) }
                )) {
                    ForEach(InAppRefreshFrequency.allCases) { freq in
                        Text(freq.label).tag(freq)
                    }
                }
            } header: {
                Text("Passages en temps réel")
            } footer: {
                Text("L'actualisation automatique se met en pause lorsque l'application passe en arrière-plan pour économiser la batterie.")
            }

            Section {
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
                    Text("Dernière vérification")
                    Spacer()
                    Text(formatTimestamp(viewModel.lastTrafficRefreshTimestamp, fallback: "Jamais vérifiée"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    IdelisHaptics.lightImpact()
                    Task { await viewModel.refreshTrafficAlerts(markReadOnSuccess: false) }
                } label: {
                    HStack {
                        Label("Actualiser l'info trafic", systemImage: "exclamationmark.triangle")
                        Spacer()
                        if viewModel.isTrafficLoading {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(viewModel.isTrafficLoading)
            } header: {
                Text("Info trafic")
            } footer: {
                Text("L'info trafic et la période de circulation sont vérifiées automatiquement à l'ouverture de l'app et du panneau Info.")
            }

            Section {
                Picker("Synchronisation à l'ouverture", selection: Binding(
                    get: {
                        viewModel.gtfsSyncFrequency == .never ? GtfsSyncFrequency.never : .dailyOnOpen
                    },
                    set: { viewModel.updateGtfsSyncFrequency($0) }
                )) {
                    Text("Quotidienne à l'ouverture").tag(GtfsSyncFrequency.dailyOnOpen)
                    Text("Manuelle uniquement").tag(GtfsSyncFrequency.never)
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
                        Label("Synchroniser les horaires (GTFS)", systemImage: "arrow.down.doc")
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
            } header: {
                Text("Horaires théoriques (GTFS)")
            }
        }
        .navigationTitle("Actualisation et horaires")
    }

    private var recapsView: some View {
        List {
            ForEach(viewModel.recapIndexItems) { item in
                Button {
                    IdelisHaptics.lightImpact()
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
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
                            Text("Récap \(String(item.year))")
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

            Section {
                Toggle(isOn: Binding(
                    get: { viewModel.usageStatsEnabled },
                    set: {
                        IdelisHaptics.selection()
                        viewModel.updateUsageStatsEnabled($0)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Compteur d'utilisateurs")
                            .font(IdelisFont.body(15, weight: .medium))
                        Text(viewModel.usageStatsEnabled
                             ? "Activé (par défaut) — statistiques anonymes"
                             : "Désactivé — aucun envoi statistique")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(IdelisPalette.primaryGreen)
            } header: {
                Text("Confidentialité & télémétrie")
            } footer: {
                Text("Lorsqu'il est activé, l'application envoie une requête de télémétrie anonyme une fois par jour maximum à l'ouverture (version de l'application préfixée ios- et version d'iOS).")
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
                        Text("Version \(appVersionText)")
                            .font(IdelisFont.body(12))
                            .foregroundStyle(.secondary)
                        Text("Réseau Idelis — Pau Béarn Pyrénées")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                NavigationLink {
                    licenseView
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Licence MIT")
                            .font(IdelisFont.body(15, weight: .medium))
                        Text("© \(licenseYearRange) kanooob, Galaxie_s9")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(.secondary)
                    }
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
                            viewModel.recentStopIds = PreferencesManager.shared.recentStopIds
                            viewModel.themeMode = PreferencesManager.shared.themeMode
                            viewModel.inAppRefreshFrequency = PreferencesManager.shared.inAppRefreshFrequency
                            viewModel.gtfsSyncFrequency = PreferencesManager.shared.gtfsSyncFrequency
                            viewModel.trafficRefreshFrequency = PreferencesManager.shared.trafficRefreshFrequency
                            viewModel.usageStatsEnabled = PreferencesManager.shared.usageStatsEnabled
                            viewModel.refreshRecapState()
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

    private var licenseYearRange: String {
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        return currentYear > 2026 ? "2026-\(String(currentYear))" : "2026"
    }

    private var licenseView: some View {
        ScrollView {
            Text("""
            MIT License

            Copyright (c) \(licenseYearRange) kanooob, Galaxie_s9

            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files (the "Software"), to deal
            in the Software without restriction, including without limitation the rights
            to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
            copies of the Software, and to permit persons to whom the Software is
            furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all
            copies or substantial portions of the Software.

            THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
            IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
            FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
            AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
            LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
            OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
            SOFTWARE.
            """)
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(.primary)
            .textSelection(.enabled)
            .padding(16)
        }
        .navigationTitle("Licence MIT")
        .navigationBarTitleDisplayMode(.inline)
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

    private var appVersionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "4.2.5"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "22"
        return "\(version) (build \(build))"
    }

    private func formatTimestamp(_ ts: TimeInterval, fallback: String) -> String {
        guard ts > 0 else { return fallback }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd/MM/yyyy 'à' HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: ts))
    }
}
