import Foundation
import SwiftSoup

enum IdelisNetworkError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case invalidResponse(String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "URL Idelis invalide."
        case .httpError(let code): return "Erreur serveur HTTP \(code)."
        case .invalidResponse(let msg): return msg
        case .emptyResponse: return "Réponse vide du serveur Idelis."
        }
    }
}

final class IdelisWebScraperService {
    static let shared = IdelisWebScraperService()

    static let baseUrl = "https://www.idelis.fr/?type=777"
    static let idelisHost = "https://www.idelis.fr"
    static let idelisReferer = "https://www.idelis.fr/"
    static let idelisOrigin = "https://www.idelis.fr"
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 8
            config.timeoutIntervalForResource = 12
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: config)
        }
    }

    var effectiveUrl: String {
        let custom = PreferencesManager.shared.webMonitoringUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? Self.baseUrl : custom
    }

    // MARK: - HTTP POST with Retry

    private func postForm(_ params: [(String, String)]) async throws -> String {
        guard let url = URL(string: effectiveUrl) else { throw IdelisNetworkError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.setValue(Self.idelisReferer, forHTTPHeaderField: "Referer")
        request.setValue(Self.idelisOrigin, forHTTPHeaderField: "Origin")
        request.setValue("text/html, */*; q=0.01", forHTTPHeaderField: "Accept")

        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        let encoded = params.map { key, val in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = val.addingPercentEncoding(withAllowedCharacters: allowed) ?? val
            return "\(k)=\(v)"
        }.joined(separator: "&")
        request.httpBody = encoded.data(using: .utf8)

        var lastError: Error?
        for attempt in 0...1 {
            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw IdelisNetworkError.httpError(http.statusCode)
                }
                return String(data: data, encoding: .utf8) ?? ""
            } catch let netErr as IdelisNetworkError {
                throw netErr
            } catch {
                lastError = error
                if attempt == 0 {
                    try? await Task.sleep(nanoseconds: 150_000_000)
                }
            }
        }
        throw lastError ?? IdelisNetworkError.emptyResponse
    }

    private func looksLikeFullHtmlPage(_ html: String) -> Bool {
        let sample = html.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600).lowercased()
        return sample.contains("<!doctype html") || sample.contains("<html")
    }

    private func resolveIdelisUrl(_ rawUrl: String?) -> String? {
        guard let clean = rawUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty else { return nil }
        if clean == "#" || clean.lowercased().hasPrefix("javascript:") { return nil }
        if clean.lowercased().hasPrefix("http://") || clean.lowercased().hasPrefix("https://") { return clean }
        if clean.hasPrefix("//") { return "https:\(clean)" }
        if clean.hasPrefix("/") { return "\(Self.idelisHost)\(clean)" }
        return "\(Self.idelisHost)/\(clean)"
    }

    static func stripAccessibilityNotice(_ text: String) -> String {
        guard !text.isEmpty else { return "" }
        let pattern = #"(?i)\(?\s*(?:(?:l['’ʼ]\s*arr[êe]t|cet\s+arr[êe]t|arr[êe]t)\s+(?:n['’ʼ]\s*est\s+pas\s+|est\s+|non\s+)?)?(?:non\s+)?accessible\s+aux\s+personnes\s+[àa]\s+mobilit[ée]\s+r[ée]duite\s*\.?\s*\)?"#
        var result = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        return result.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r-–—:,;•·"))
    }

    static func extractQuaiLabel(_ rawStopOrQuai: String?) -> String? {
        guard let clean = rawStopOrQuai?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty else { return nil }
        guard let regex = try? NSRegularExpression(pattern: #"\bquai[s]?\s*[:\-]?\s*([a-z]\d?|\d{1,2})\b"#, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)),
              let range = Range(match.range(at: 1), in: clean) else { return nil }
        return "Quai \(clean[range].uppercased())"
    }

    func containsNotServedText(_ text: String?) -> Bool {
        guard let text, !text.isEmpty else { return false }
        let normalized = text
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "ʼ", with: "'")
            .lowercased()
        return normalized.contains("cet arrêt n'est pas desservi")
            || normalized.contains("cet arret n'est pas desservi")
            || normalized.contains("n'est pas desservi")
    }

    // MARK: - 1. Autocomplete Stops

    func autocompleteStops(searchTerm: String) async throws -> [IdelisWebStop] {
        let trimmed = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let html = try await postForm([
            ("requete", "autocomplete"),
            ("requete_val[search]", trimmed)
        ])

        if html.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ajax only" {
            throw IdelisNetworkError.invalidResponse("La recherche d'arrêts Idelis a renvoyé une réponse incomplète.")
        }
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        let doc = try SwiftSoup.parse(html)
        var stops: [IdelisWebStop] = []
        var seenPoles = Set<String>()

        let elements = try doc.select("li[data-value], li[data-pole], a[data-pole]")
        for el in elements.array() {
            let anchor = el.tagName() == "a" ? el : try el.select("a[data-pole]").first()
            let poleCandidates = [
                try anchor?.attr("data-pole"),
                try el.attr("data-pole"),
                try el.attr("data-value"),
                try el.text()
            ]
            let pole = poleCandidates.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""

            let nameCandidates = [
                try anchor?.text(),
                try el.text()
            ]
            let name = nameCandidates.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""

            if !pole.isEmpty && !name.isEmpty && seenPoles.insert(pole.lowercased()).inserted {
                stops.append(IdelisWebStop(pole: pole, name: name))
            }
        }

        if stops.isEmpty && !looksLikeFullHtmlPage(html) {
            let lis = try doc.select("li")
            for li in lis.array() {
                let text = try li.text().trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty && seenPoles.insert(text.lowercased()).inserted {
                    stops.append(IdelisWebStop(pole: text, name: text))
                }
            }
        }

        return stops
    }

    // MARK: - 2. Stop Monitoring (Exact Android parsing parity)

    func getStopMonitoring(poleName: String) async throws -> IdelisWebMonitoringResult {
        let trimmed = poleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw IdelisNetworkError.invalidResponse("Nom de pôle vide")
        }

        let html = try await postForm([
            ("requete", "stop_monitoring"),
            ("requete_val[pole]", trimmed)
        ])

        if html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            html.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ajax only" {
            throw IdelisNetworkError.invalidResponse("Réponse vide ou incomplète du serveur Idelis. Veuillez réessayer.")
        }

        let parsed = try parseStopMonitoringHtml(poleName: trimmed, html: html)
        if parsed.departures.isEmpty && !parsed.isStopNotServed && parsed.alertMessage == nil && looksLikeFullHtmlPage(html) {
            throw IdelisNetworkError.invalidResponse("Le serveur Idelis a renvoyé une page d'erreur ou une redirection.")
        }
        return parsed
    }

    func parseStopMonitoringHtml(poleName: String, html: String) throws -> IdelisWebMonitoringResult {
        let doc = try SwiftSoup.parse(html)
        let alertText = try doc.select(".alert, .alert-info, .alert-warning, .alert-danger").first()?.text()
        let alertMessage = alertText.map { Self.stripAccessibilityNotice($0) }.flatMap { $0.isEmpty ? nil : $0 }

        let fullDocText = try doc.text()
        let isStopNotServed = containsNotServedText(fullDocText)

        var departures: [IdelisWebDeparture] = []
        var rawNotServedEntries: [NotServedEntry] = []

        var groups = try doc.select(".ligne-group")
        if groups.isEmpty() {
            groups = try doc.select(".line-group, [data-ligne], .stop-monitoring-line")
        }

        for group in groups.array() {
            let imgPicto = try group.select("img.picto-ligne").first()
                ?? group.select("img[src*='picto'], img[src*='ligne'], img[alt*='Ligne']").first()
            let pictoSrc = resolveIdelisUrl(try imgPicto?.attr("src"))
            let pictoAlt = try imgPicto?.attr("alt").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let dataLigne = try group.attr("data-ligne").trimmingCharacters(in: .whitespacesAndNewlines)
            let groupText = try group.text()

            let lineRef = extractLineRef(alt: pictoAlt, src: pictoSrc, fallbackText: dataLigne.isEmpty ? groupText : dataLigne)
            let lineName = IdelisDisplayFormatter.formatLineLabel(lineRef)
            let lineColorHex = IdelisDefaults.lineColorHex(for: lineRef)

            var currentDirection = ""
            var currentQuai: String?
            var isCurrentNotServed = false
            var hasNotServedInDirection = false
            var notServedTimes: [String] = []

            func flushNotServed() {
                if hasNotServedInDirection || !notServedTimes.isEmpty {
                    let cleanDir = cleanNotServedText(currentDirection)
                    let dirDisplay = cleanDir.isEmpty ? "Direction non précisée" : cleanDir
                    let formattedQuai = Self.extractQuaiLabel(currentQuai)
                    let finalDir = formattedQuai != nil ? "\(dirDisplay) (\(formattedQuai!))" : dirDisplay
                    rawNotServedEntries.append(NotServedEntry(
                        lineRef: lineRef,
                        lineName: lineName,
                        linePictoUrl: pictoSrc,
                        lineColorHex: lineColorHex,
                        direction: finalDir,
                        times: Array(Set(notServedTimes)).sorted()
                    ))
                }
                hasNotServedInDirection = false
                notServedTimes.removeAll()
            }

            // Parité exacte Android : priorité aux .row enfants directs
            var rows = group.children().array().flatMap { child -> [Element] in
                if child.hasClass("row") { return [child] }
                return (try? child.select(".row").array()) ?? []
            }
            if rows.isEmpty {
                rows = try group.select(".stop-monitoring-row, .direction-row, .horaires-row, li").array()
                    .filter { $0 !== group }
            }
            if rows.isEmpty {
                rows = group.children().array()
            }

            for row in rows {
                let dirSpan = try row.select("span.text-black-50").first()
                    ?? row.select(".direction, .stop-direction, [class*='direction']").first()
                let timeBoxes = try row.select(".p-1.text-center.border, .border.rounded, .horaire-box, .time-box, [data-horaire]").array()

                if let dirSpan {
                    flushNotServed()
                    let text = try dirSpan.text()
                    let rowText = try row.text()
                    isCurrentNotServed = containsNotServedText(text) || containsNotServedText(rowText)
                    if isCurrentNotServed {
                        hasNotServedInDirection = true
                        notServedTimes.append(contentsOf: extractTimes(from: rowText))
                    }
                    let parsedDir = parseDirectionAndQuai(text)
                    currentDirection = cleanNotServedText(parsedDir.0)
                    currentQuai = parsedDir.1.map { cleanNotServedText($0) }.flatMap { $0.isEmpty ? nil : $0 }
                    if timeBoxes.isEmpty { continue }
                }

                if !timeBoxes.isEmpty {
                    for box in timeBoxes {
                        let boxText = try box.text().trimmingCharacters(in: .whitespacesAndNewlines)
                        let dataHoraire = try box.attr("data-horaire").trimmingCharacters(in: .whitespacesAndNewlines)

                        if containsNotServedText(boxText) || isCurrentNotServed {
                            hasNotServedInDirection = true
                            let extracted = extractTimes(from: boxText)
                            notServedTimes.append(contentsOf: extracted.isEmpty ? extractTimes(from: dataHoraire) : extracted)
                            continue
                        }

                        guard !currentDirection.isEmpty else { continue }

                        // Détection temps réel IDENTIQUE à Android (IdelisWebScraperService.kt L561-570)
                        let hasRealtimeImg = (try? box.select("img.img-realtime, img[src*='realtime']").isEmpty()) == false
                        let isRealTime = box.hasClass("bg-primary")
                            || box.hasClass("text-white")
                            || hasRealtimeImg

                        var rawText = boxText.isEmpty ? dataHoraire : boxText
                        // Cas particulier constaté : image realtime seule sans texte = bus imminent (0 min)
                        if rawText.isEmpty && isRealTime {
                            rawText = "Imminent"
                        }

                        guard !rawText.isEmpty && !containsNotServedText(rawText) else { continue }
                        let hasValidTime = rawText.range(of: #"\d"#, options: .regularExpression) != nil
                            || rawText.lowercased().contains("imminent")
                            || rawText.lowercased().contains("proche")
                        guard hasValidTime else { continue }

                        let waitMins = computeWaitMinutes(timeText: rawText)
                        departures.append(IdelisWebDeparture(
                            lineRef: lineRef,
                            lineName: lineName,
                            linePictoUrl: pictoSrc,
                            direction: currentDirection,
                            stopQuai: Self.extractQuaiLabel(currentQuai),
                            timeText: rawText,
                            isRealTime: isRealTime,
                            waitMinutes: waitMins
                        ))
                    }
                } else {
                    let rowText = try row.text()
                    if containsNotServedText(rowText) || isCurrentNotServed {
                        hasNotServedInDirection = true
                        notServedTimes.append(contentsOf: extractTimes(from: rowText))
                    }
                }
            }
            flushNotServed()
        }

        // Fusionner les entrées non desservies d'une même ligne et direction
        var mergedDict: [String: NotServedEntry] = [:]
        for entry in rawNotServedEntries {
            let key = "\(entry.lineRef.uppercased())|\(entry.direction.lowercased())"
            if let existing = mergedDict[key] {
                let combinedTimes = Array(Set(existing.times + entry.times)).sorted()
                mergedDict[key] = NotServedEntry(
                    lineRef: existing.lineRef,
                    lineName: existing.lineName,
                    linePictoUrl: existing.linePictoUrl ?? entry.linePictoUrl,
                    lineColorHex: existing.lineColorHex,
                    direction: existing.direction,
                    times: combinedTimes
                )
            } else {
                mergedDict[key] = entry
            }
        }
        let mergedNotServed = Array(mergedDict.values)

        let notServedMsg: String?
        if isStopNotServed {
            if let alert = alertMessage, containsNotServedText(alert) {
                notServedMsg = alert
            } else if mergedNotServed.isEmpty {
                notServedMsg = "Cet arrêt n'est pas desservi actuellement."
            } else {
                notServedMsg = nil
            }
        } else {
            notServedMsg = nil
        }

        return IdelisWebMonitoringResult(
            pole: poleName,
            departures: departures,
            alertMessage: alertMessage,
            isStopNotServed: isStopNotServed && departures.isEmpty,
            notServedMessage: notServedMsg,
            notServedEntries: mergedNotServed
        )
    }

    func convertToDepartureComparisons(_ webDepartures: [IdelisWebDeparture], poleName: String) -> [DepartureComparison] {
        var parisCalendar = Calendar(identifier: .gregorian)
        parisCalendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current

        let formatter = DateFormatter()
        formatter.timeZone = parisCalendar.timeZone
        formatter.dateFormat = "HH:mm"

        var seenKeys = Set<String>()
        var results: [DepartureComparison] = []

        for (idx, dep) in webDepartures.enumerated() {
            let waitMins = dep.waitMinutes ?? 0
            let colorHex = IdelisDefaults.lineColorHex(for: dep.lineRef)
            let textHex = IdelisDefaults.contrastTextHex(for: colorHex)

            var clockTime: String
            if let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*[:hH]\s*(\d{2})"#),
               let match = regex.firstMatch(in: dep.timeText, range: NSRange(dep.timeText.startIndex..., in: dep.timeText)),
               let hRange = Range(match.range(at: 1), in: dep.timeText),
               let mRange = Range(match.range(at: 2), in: dep.timeText),
               let h = Int(dep.timeText[hRange]),
               let m = Int(dep.timeText[mRange]) {
                clockTime = String(format: "%02d:%02d", h % 24, min(max(m, 0), 59))
            } else {
                let targetDate = parisCalendar.date(byAdding: .minute, value: waitMins, to: Date()) ?? Date()
                clockTime = formatter.string(from: targetDate)
            }

            // Déduplication intelligente par ligne + direction + horaire
            let dedupKey = "\(dep.lineRef.uppercased())|\(dep.direction.lowercased())|\(clockTime)|\(dep.isRealTime)"
            guard seenKeys.insert(dedupKey).inserted else { continue }

            let quaiLabel = Self.extractQuaiLabel(dep.stopQuai)
            let destWithQuai = dep.direction + (quaiLabel.map { " (\($0))" } ?? "")

            results.append(DepartureComparison(
                id: "web_\(dep.lineRef)_\(dep.direction)_\(idx)_\(clockTime)",
                lineRef: dep.lineRef,
                lineName: dep.lineName,
                destinationName: destWithQuai,
                routeColorHex: colorHex,
                routeTextColorHex: textHex,
                aimedDepartureTimeFormatted: clockTime,
                expectedDepartureTimeFormatted: dep.isRealTime ? clockTime : nil,
                delayMinutes: 0,
                status: dep.isRealTime ? .onTime : .theoreticalOnly,
                isRealTime: dep.isRealTime,
                minutesUntilDeparture: waitMins,
                comparisonLabel: dep.isRealTime ? "Temps réel idelis.fr (direct)" : "Horaire prévu",
                iconUrl: dep.linePictoUrl
            ))
        }

        return results.sorted { lhs, rhs in
            if lhs.minutesUntilDeparture != rhs.minutesUntilDeparture {
                return lhs.minutesUntilDeparture < rhs.minutesUntilDeparture
            }
            return lhs.lineRef.localizedStandardCompare(rhs.lineRef) == .orderedAscending
        }
    }

    // MARK: - 3. Infos Trafic & Période active

    /// Récupère la période de circulation active directement depuis la page d'accueil officielle d'idelis.fr.
    func fetchCurrentPeriodFromWeb() async -> IdelisPeriod? {
        guard let url = URL(string: Self.idelisReferer) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let html = String(data: data, encoding: .utf8),
              !html.isEmpty else {
            return nil
        }
        return parseCurrentPeriodFromHtml(html)
    }

    func parseCurrentPeriodFromHtml(_ html: String) -> IdelisPeriod? {
        guard !html.isEmpty, let doc = try? SwiftSoup.parse(html, Self.idelisHost) else { return nil }

        func periodFromKeyword(_ keyword: String) -> IdelisPeriod? {
            switch keyword.lowercased() {
            case "orange": return .orange
            case "bleu", "bleue": return .bleue
            case "gris", "grise": return .grise
            case "vert", "verte": return .verte
            case "blanc", "blanche": return .blanche
            default: return nil
            }
        }

        func detectSinglePeriod(_ raw: String) -> IdelisPeriod? {
            let fold = raw.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR")).lowercased()
            guard !fold.isEmpty,
                  let regex = try? NSRegularExpression(pattern: #"\b(?:periode\s+)?(orange|bleue?|grise?|verte?|blanche?)\b"#) else { return nil }
            let matches = regex.matches(in: fold, range: NSRange(fold.startIndex..., in: fold))
            var found: [IdelisPeriod] = []
            for match in matches {
                if let r = Range(match.range(at: 1), in: fold),
                   let p = periodFromKeyword(String(fold[r])),
                   !found.contains(p) {
                    found.append(p)
                }
            }
            return found.count == 1 ? found.first : nil
        }

        let fullText = (try? doc.text()) ?? ""
        let fullFold = fullText.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR")).lowercased()

        // 1. Formulation contextuelle ("aujourd'hui période orange", "période en cours bleue")
        let contextualPatterns = [
            #"(?:aujourd\s*hui|ce\s*jour|du\s*jour|en\s*cours|actuelle?)[^.]{0,50}?\b(?:periode\s+)?(orange|bleue?|grise?|verte?|blanche?)\b"#,
            #"\bperiode\s+(orange|bleue?|grise?|verte?|blanche?)\b[^.]{0,30}?(?:aujourd\s*hui|en\s*cours|actuelle?)"#
        ]
        for pattern in contextualPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let matches = regex.matches(in: fullFold, range: NSRange(fullFold.startIndex..., in: fullFold))
                var found: [IdelisPeriod] = []
                for m in matches {
                    if let r = Range(m.range(at: 1), in: fullFold),
                       let p = periodFromKeyword(String(fullFold[r])),
                       !found.contains(p) {
                        found.append(p)
                    }
                }
                if found.count == 1 { return found.first }
            }
        }

        // 2. Conteneurs ciblés de période
        if let els = try? doc.select("[class*=periode], [id*=periode], [class*=period], [id*=period], .jour-type, .calendar-today, .today") {
            var found: [IdelisPeriod] = []
            for el in els.array() {
                let text = ((try? el.text()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if text.count <= 220, let single = detectSinglePeriod(text), !found.contains(single) {
                    found.append(single)
                }
            }
            if found.count == 1 { return found.first }
        }

        // 3. Images actives (ex: periode-bleue.png)
        if let imgs = try? doc.select("img[src*='periode' i], img[alt*='periode' i], img[alt*='période' i]") {
            var found: [IdelisPeriod] = []
            for img in imgs.array() {
                let combined = "\((try? img.attr("alt")) ?? "") \((try? img.attr("title")) ?? "") \((try? img.attr("src")) ?? "")"
                if let single = detectSinglePeriod(combined), !found.contains(single) {
                    found.append(single)
                }
            }
            if found.count == 1 { return found.first }
        }

        // 4. Mention unique explicite "période <couleur>"
        if let regex = try? NSRegularExpression(pattern: #"\bperiode\s+(orange|bleue?|grise?|verte?|blanche?)\b"#) {
            let matches = regex.matches(in: fullFold, range: NSRange(fullFold.startIndex..., in: fullFold))
            var found: [IdelisPeriod] = []
            for m in matches {
                if let r = Range(m.range(at: 1), in: fullFold),
                   let p = periodFromKeyword(String(fullFold[r])),
                   !found.contains(p) {
                    found.append(p)
                }
            }
            if found.count == 1 { return found.first }
        }

        return nil
    }

    func getInfosTrafic() async throws -> [IdelisWebTrafficAlert] {
        let html = try await postForm([
            ("requete", "infostrafic"),
            ("requete_val[lignesfav]", "0")
        ])

        if html.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ajax only" {
            throw IdelisNetworkError.invalidResponse("Réponse incomplète du serveur Idelis pour les infos trafic.")
        }
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        return try parseInfosTraficHtml(html)
    }

    private func extractBestPlanLink(in item: Element) -> (url: String, anchorText: String)? {
        guard let links = try? item.select("a[href]") else { return nil }
        var best: (url: String, anchorText: String, score: Int)?
        for link in links.array() {
            let rawHref = (try? link.attr("href")) ?? ""
            guard let resolved = resolveIdelisUrl(rawHref) else { continue }
            let lower = resolved.lowercased()
            let text = ((try? link.text()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerText = text.lowercased()

            var score = 1
            if lower.hasSuffix(".pdf") || lower.contains(".pdf?") { score += 50 }
            if lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".webp") { score += 35 }
            if lower.contains("plan") || lowerText.contains("plan") || lowerText.contains("déviation") || lowerText.contains("deviation") { score += 25 }
            if lower.contains("type=778") { score += 10 }
            if lower.contains("infostrafic") && !lower.contains("plan") && !lower.contains(".pdf") { score -= 5 }

            if best == nil || score > best!.score {
                best = (resolved, text, score)
            }
        }
        return best.map { ($0.url, $0.anchorText) }
    }

    func parseInfosTraficHtml(_ html: String) throws -> [IdelisWebTrafficAlert] {
        let doc = try SwiftSoup.parse(html, Self.idelisHost)
        var items = try doc.select(".alert-item")
        if items.isEmpty() {
            items = try doc.select(".infotrafic-item, .perturbation-item, .trafic-item, div:has(> a[href*='type=778'])")
        }

        var alerts: [IdelisWebTrafficAlert] = []
        for (idx, item) in items.array().enumerated() {
            let bestLink = extractBestPlanLink(in: item)
            let deviationLink = bestLink?.url
            let anchorText = bestLink?.anchorText ?? ""

            var pictos: [String] = []
            var lineRefs: [String] = []
            let imgs = try item.select("img.picto-ligne, img[src*='picto'], img[src*='ligne'], img[alt*='Ligne'], img")
            for img in imgs.array() {
                let src = resolveIdelisUrl(try img.attr("src"))
                let alt = try img.attr("alt").trimmingCharacters(in: .whitespacesAndNewlines)
                let looksLikePicto = img.hasClass("picto-ligne")
                    || (src?.lowercased().contains("picto") == true)
                    || (src?.lowercased().contains("ligne") == true)
                    || alt.lowercased().contains("ligne")
                    || alt.lowercased() == "fébus"
                    || alt.lowercased() == "febus"
                    || alt.lowercased() == "coxitis"

                if looksLikePicto {
                    if let src, !pictos.contains(src) { pictos.append(src) }
                    if let code = extractLineRefOrNull(alt: alt, src: src), !lineRefs.contains(code) {
                        lineRefs.append(code)
                    }
                }
            }

            if lineRefs.isEmpty {
                let badges = try item.select(".badge, .ligne-badge, .picto-text")
                for badge in badges.array() {
                    let code = try badge.text()
                        .replacingOccurrences(of: "(?i)^ligne\\s+", with: "", options: .regularExpression)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .uppercased()
                    if !code.isEmpty && code.count <= 6 && !lineRefs.contains(code) {
                        lineRefs.append(code)
                    }
                }
            }

            let titleEl = try item.select(".alert-title, .title, h1, h2, h3, h4, h5, strong, .fw-bold, .font-weight-bold").first()
            let rawTitle = try titleEl?.text().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let dateEl = try item.select(".alert-date, .date, time, .text-muted, small").first()
            let dateText = try dateEl?.text().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            // Préserver l'ordre exact des paragraphes (ne surtout PAS utiliser Set!)
            var seenDesc = Set<String>()
            var descParagraphs: [String] = []
            for el in try item.select(".alert-description, .alert-body, .alert-text, .description, p").array() {
                let txt = ((try? el.text()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !txt.isEmpty && txt != rawTitle && txt != anchorText && txt != dateText && seenDesc.insert(txt).inserted {
                    descParagraphs.append(txt)
                }
            }

            var description = descParagraphs.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if description.isEmpty, let clone = item.copy() as? Element {
                try? clone.select(".alert-title, .title, h1, h2, h3, h4, h5, a[href], .alert-date, .date, time").remove()
                description = ((try? clone.text()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let title = rawTitle.isEmpty
                ? (description.split(separator: "\n").first.map { String($0.prefix(90)) } ?? "Perturbation réseau Idelis")
                : rawTitle

            if !title.isEmpty || !description.isEmpty || deviationLink != nil {
                alerts.append(IdelisWebTrafficAlert(
                    id: "infotrafic_\(idx)_\(title.hashValue)",
                    title: title,
                    description: description == title ? "" : description,
                    affectedLines: lineRefs,
                    affectedLinePictos: pictos,
                    deviationLink: deviationLink,
                    publishedDate: dateText
                ))
            }
        }
        return alerts
    }

    // MARK: - Parsing Helpers

    private func extractLineRefOrNull(alt: String, src: String?) -> String? {
        if let regex = try? NSRegularExpression(pattern: #"Ligne\s+([A-Za-z0-9]+)"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: alt, range: NSRange(alt.startIndex..., in: alt)),
           let range = Range(match.range(at: 1), in: alt) {
            return String(alt[range]).uppercased()
        }
        if alt.caseInsensitiveCompare("Fébus") == .orderedSame || alt.caseInsensitiveCompare("Febus") == .orderedSame { return "F" }
        if alt.caseInsensitiveCompare("Coxitis") == .orderedSame { return "COXI" }
        if let src,
           let regex = try? NSRegularExpression(pattern: #"/([A-Za-z0-9_-]+)\.(png|jpg|jpeg|svg|webp)"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: src, range: NSRange(src.startIndex..., in: src)),
           let range = Range(match.range(at: 1), in: src) {
            var code = String(src[range]).uppercased()
            code = code.replacingOccurrences(of: "PICTO_", with: "")
                .replacingOccurrences(of: "LIGNE_", with: "")
                .replacingOccurrences(of: "LINE_", with: "")
            if (1...6).contains(code.count) { return code }
        }
        return nil
    }

    private func extractLineRef(alt: String, src: String?, fallbackText: String) -> String {
        if let found = extractLineRefOrNull(alt: alt, src: src) { return found }
        let trimmed = fallbackText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.count <= 6 && !trimmed.isEmpty { return trimmed }
        return "BUS"
    }

    private func parseDirectionAndQuai(_ text: String) -> (String, String?) {
        var clean = Self.stripAccessibilityNotice(text)
        clean = clean.replacingOccurrences(of: #"(?i)^\s*Direction\s*:\s*"#, with: "", options: .regularExpression)
        let quai = Self.extractQuaiLabel(clean)
        if let quaiRange = clean.range(of: #"(?i)\s*[-–—]?\s*\bquai[s]?\s*[:\-]?\s*([a-z]\d?|\d{1,2})\b"#, options: .regularExpression) {
            clean.removeSubrange(quaiRange)
        }
        return (clean.trimmingCharacters(in: .whitespacesAndNewlines), quai)
    }

    private func cleanNotServedText(_ text: String) -> String {
        var clean = Self.stripAccessibilityNotice(text)
        clean = clean.replacingOccurrences(of: #"(?i)cet\s+arr[êe]t\s+n['’ʼ]est\s+pas\s+desservi[^.\n]*"#, with: "", options: .regularExpression)
        return clean.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r-–—:,;"))
    }

    private func extractTimes(from text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\b(\d{1,2}\s*[:hH]\s*\d{2})\b"#) else { return [] }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { match in
            guard let r = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[r]).replacingOccurrences(of: " ", with: "")
        }
    }

    private func computeWaitMinutes(timeText: String) -> Int {
        let lower = timeText.lowercased()
        if lower.contains("imminent") || lower.contains("proche") { return 0 }

        if let regex = try? NSRegularExpression(pattern: #"(\d+)\s*min"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let range = Range(match.range(at: 1), in: lower),
           let mins = Int(lower[range]) {
            return max(0, mins)
        }

        if let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*[:hH]\s*(\d{2})"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let hRange = Range(match.range(at: 1), in: lower),
           let mRange = Range(match.range(at: 2), in: lower),
           let h = Int(lower[hRange]),
           let m = Int(lower[mRange]) {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
            let now = Date()
            let comps = cal.dateComponents([.year, .month, .day], from: now)
            var targetComps = comps
            targetComps.hour = h % 24
            targetComps.minute = m
            if var target = cal.date(from: targetComps) {
                if target.timeIntervalSince(now) < -60 {
                    target = cal.date(byAdding: .day, value: 1, to: target) ?? target
                }
                return max(0, Int(round(target.timeIntervalSince(now) / 60.0)))
            }
        }
        return 0
    }
}
