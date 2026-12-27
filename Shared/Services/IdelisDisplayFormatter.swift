import Foundation
import SwiftUI

extension Color {
    init(hex: String, default defaultColor: Color = Color(red: 0.549, green: 0.576, blue: 0.365)) {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard let value = UInt64(clean, radix: 16) else {
            self = defaultColor
            return
        }
        if clean.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b)
        } else if clean.count == 8 {
            let a = Double((value >> 24) & 0xFF) / 255.0
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b, opacity: a)
        } else {
            self = defaultColor
        }
    }
}

enum IdelisDisplayFormatter {
    struct FormattedDestination {
        let destination: String
        let quai: String?
        var fullDisplay: String {
            if let quai { return "\(destination) (\(quai))" }
            return destination
        }
    }

    struct FormattedDepartureTiming {
        let waitTimeText: String
        let arrivalLabelText: String
        let punctualityText: String
        let effectiveDelayMinutes: Int
    }

    private static let knownAcronyms: Set<String> = [
        "CST", "SNCF", "UPPA", "LP", "CH", "ZAC", "ZI", "IUT", "BTP",
        "CFA", "ESAT", "EHPAD", "MJC", "TER", "PR", "P+R", "RER",
        "COXI", "COX", "T1", "T2", "T3", "T4", "L1", "L2",
        "I", "II", "III", "IV", "V", "VI"
    ]

    private static let lowercaseConnectors: Set<String> = [
        "de", "du", "des", "la", "le", "les", "au", "aux", "en", "et", "sur", "sous", "à"
    ]

    private static let accentCorrections: [String: String] = [
        "cite": "cité", "cites": "cités", "multimedia": "multimédia",
        "hopital": "hôpital", "hopitaux": "hôpitaux", "universite": "université",
        "pole": "pôle", "poles": "pôles", "febus": "fébus",
        "mazeres": "mazères", "billere": "billère", "morlaas": "morlaàs",
        "jurancon": "jurançon", "francois": "françois", "pyrenees": "pyrénées",
        "chateau": "château", "etats": "états", "eglise": "église",
        "lycee": "lycée", "college": "collège", "allee": "allée", "allees": "allées",
        "therese": "thérèse", "helene": "hélène", "andre": "andré", "rene": "rené",
        "pere": "père", "leon": "léon", "marechal": "maréchal", "general": "général",
        "aeroport": "aéroport", "chene": "chêne", "chenes": "chênes",
        "pres": "prés", "theatre": "théâtre", "mediatheque": "médiathèque",
        "republique": "république", "resistance": "résistance", "liberation": "libération",
        "etudiants": "étudiants", "ecole": "école", "ecoles": "écoles",
        "bearn": "béarn", "sevignacq": "sévignacq"
    ]

    static func formatLineLabel(_ lineRef: String) -> String {
        let clean = lineRef.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = clean.uppercased()
        if IdelisDefaults.isFebusLineCode(clean) {
            return "Fébus"
        }
        if IdelisDefaults.isCoxitisLineCode(clean) {
            return "Coxitis"
        }
        if IdelisDefaults.isOvaligneLineCode(clean) {
            return IdelisDefaults.ovaligneDisplayName
        }
        if clean.lowercased().hasPrefix("ligne ") {
            let suffix = String(clean.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
            return "Ligne \(suffix.uppercased())"
        }
        if clean.lowercased().hasPrefix("ligne") && clean.count > 5 {
            let suffix = String(clean.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
            return "Ligne \(suffix.uppercased())"
        }
        return "Ligne \(upper)"
    }

    static func formatDestinationParts(_ rawDestination: String) -> FormattedDestination {
        let trimmed = rawDestination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return FormattedDestination(destination: "", quai: nil) }

        if let regex = try? NSRegularExpression(pattern: #"\s*\((Quai\s+[^)]+)\)\s*$"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let quaiRange = Range(match.range(at: 1), in: trimmed),
           let fullRange = Range(match.range, in: trimmed) {
            let rawQuai = String(trimmed[quaiRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = rawQuai.replacingOccurrences(of: "(?i)^quai\\s*", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedQuai = rest.isEmpty ? "Quai" : "Quai \(rest.uppercased())"
            let main = String(trimmed[..<fullRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            return FormattedDestination(destination: formatLocationName(main), quai: normalizedQuai)
        }

        return FormattedDestination(destination: formatLocationName(trimmed), quai: nil)
    }

    static func formatLocationName(_ rawName: String) -> String {
        var cleaned = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: #"([A-Za-zÀ-ÖØ-öø-ÿ]+)\.(?=[A-Za-zÀ-ÖØ-öø-ÿ]{2,})"#, with: "$1. ", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard !cleaned.isEmpty else { return "" }

        let tokens = cleaned.split(separator: " ").map(String.init)
        return tokens.enumerated().map { idx, token in
            formatSpaceToken(token, isFirstToken: idx == 0)
        }.joined(separator: " ")
    }

    private static func formatSpaceToken(_ token: String, isFirstToken: Bool) -> String {
        if token == "-" || token == "–" || token == "/" || token == "•" { return token }
        let hyphenParts = token.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        if hyphenParts.count > 1 {
            return hyphenParts.enumerated().map { idx, part in
                formatWordWithApostrophe(part, isFirstToken: isFirstToken && idx == 0, allowLowerConnector: idx > 0)
            }.joined(separator: "-")
        }
        return formatWordWithApostrophe(token, isFirstToken: isFirstToken, allowLowerConnector: !isFirstToken)
    }

    private static func formatWordWithApostrophe(_ word: String, isFirstToken: Bool, allowLowerConnector: Bool) -> String {
        if let aposIdx = word.firstIndex(where: { $0 == "'" || $0 == "’" }),
           aposIdx > word.startIndex && word.index(after: aposIdx) < word.endIndex {
            let prefix = String(word[..<aposIdx])
            let apos = String(word[aposIdx])
            let stem = String(word[word.index(after: aposIdx)...])
            let formattedPrefix: String
            if prefix.count == 1 && prefix.lowercased() == "d" && !isFirstToken {
                formattedPrefix = "d"
            } else if prefix.count == 1 && prefix.lowercased() == "l" {
                formattedPrefix = (prefix.first?.isLowercase == true && !isFirstToken) ? "l" : "L"
            } else {
                formattedPrefix = formatSimpleWord(prefix, isFirstToken: isFirstToken, allowLowerConnector: allowLowerConnector)
            }
            let formattedStem = formatSimpleWord(stem, isFirstToken: true, allowLowerConnector: false)
            return "\(formattedPrefix)\(apos)\(formattedStem)"
        }
        return formatSimpleWord(word, isFirstToken: isFirstToken, allowLowerConnector: allowLowerConnector)
    }

    private static func formatSimpleWord(_ word: String, isFirstToken: Bool, allowLowerConnector: Bool) -> String {
        guard !word.isEmpty else { return word }
        let hasTrailingDot = word.hasSuffix(".")
        let core = hasTrailingDot ? String(word.dropLast()) : word
        guard !core.isEmpty else { return word }

        let upper = core.uppercased()
        if core.count == 1, let ch = core.first, ch.isLetter {
            let single = (!isFirstToken && allowLowerConnector && core.lowercased() == "à") ? "à" : upper
            return hasTrailingDot ? "\(single)." : single
        }
        if knownAcronyms.contains(upper) || core.contains(".") {
            return word
        }

        let lowerCore = core.lowercased(with: Locale(identifier: "fr_FR"))
        if allowLowerConnector && !isFirstToken && lowercaseConnectors.contains(lowerCore) {
            return hasTrailingDot ? "\(lowerCore)." : lowerCore
        }

        let lowerFolded = core.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR")).lowercased()
        let lettersOnly = core.filter { $0.isLetter }
        let isAllUpper = lettersOnly.count >= 2 && lettersOnly.allSatisfy { $0.isUppercase }

        let resolved: String
        if let accented = accentCorrections[lowerFolded] {
            if isAllUpper || core.first?.isUppercase == true {
                resolved = accented.prefix(1).uppercased() + accented.dropFirst()
            } else {
                resolved = accented
            }
        } else if isAllUpper {
            resolved = lowerCore.prefix(1).uppercased() + lowerCore.dropFirst()
        } else {
            resolved = core
        }
        return hasTrailingDot ? "\(resolved)." : resolved
    }

    static func formatDestinationFull(_ rawDestination: String) -> String {
        formatDestinationParts(rawDestination).fullDisplay
    }

    static func parseClockMinutesOfDay(_ rawTime: String?) -> Int? {
        guard let raw = rawTime?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        guard let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*[:hH]\s*(\d{2})"#),
              let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
              let hRange = Range(match.range(at: 1), in: raw),
              let mRange = Range(match.range(at: 2), in: raw),
              let hour = Int(raw[hRange]),
              let minute = Int(raw[mRange]),
              (0...29).contains(hour), (0...59).contains(minute) else { return nil }
        return ((hour * 60 + minute) % 1440 + 1440) % 1440
    }

    static func formatMinutesOfDay(_ minutesOfDay: Int) -> String {
        let wrapped = ((minutesOfDay % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", wrapped / 60, wrapped % 60)
    }

    static func computeClockDiffMinutes(expectedMinutesOfDay: Int, aimedMinutesOfDay: Int) -> Int {
        var diff = expectedMinutesOfDay - aimedMinutesOfDay
        if diff > 720 { diff -= 1440 }
        if diff < -720 { diff += 1440 }
        return diff
    }

    static func resolveDepartureTiming(departure: DepartureComparison, showSimulatedDelays: Bool = false) -> FormattedDepartureTiming {
        let hasLiveStatus = departure.isRealTime || showSimulatedDelays
        let aimedMinutesOfDay = parseClockMinutesOfDay(departure.aimedDepartureTimeFormatted)
        let expectedMinutesOfDay = parseClockMinutesOfDay(departure.expectedDepartureTimeFormatted)

        let effectiveDelay: Int
        if !hasLiveStatus {
            effectiveDelay = 0
        } else if departure.delayMinutes != 0 {
            effectiveDelay = departure.delayMinutes
        } else if departure.hasRealGtfsMatch,
                  !departure.isDelayIndeterminate,
                  let aimed = aimedMinutesOfDay,
                  let expected = expectedMinutesOfDay {
            let computed = computeClockDiffMinutes(expectedMinutesOfDay: expected, aimedMinutesOfDay: aimed)
            effectiveDelay = abs(computed) <= 180 ? computed : 0
        } else {
            effectiveDelay = 0
        }

        let arrivalClockTime: String
        if departure.isRealTime, let expected = expectedMinutesOfDay {
            arrivalClockTime = formatMinutesOfDay(expected)
        } else if departure.isRealTime, let aimed = aimedMinutesOfDay {
            arrivalClockTime = formatMinutesOfDay(aimed + effectiveDelay)
        } else if !departure.isRealTime, let aimed = aimedMinutesOfDay {
            arrivalClockTime = formatMinutesOfDay(aimed)
        } else if !departure.isRealTime, let expected = expectedMinutesOfDay {
            arrivalClockTime = formatMinutesOfDay(expected)
        } else {
            let cal = Calendar.current
            let target = cal.date(byAdding: .minute, value: max(0, departure.minutesUntilDeparture), to: Date()) ?? Date()
            let comps = cal.dateComponents([.hour, .minute], from: target)
            arrivalClockTime = String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
        }

        let mins = max(0, departure.minutesUntilDeparture)
        let waitText: String
        if mins <= 0 {
            waitText = departure.isRealTime ? "Imminent" : "Maintenant"
        } else if mins == 1 {
            waitText = "Dans 1min"
        } else if mins >= 60 {
            let h = mins / 60
            let m = mins % 60
            waitText = m == 0 ? "Dans \(h)h" : String(format: "Dans %dh%02d", h, m)
        } else {
            waitText = "Dans \(mins)min"
        }

        let arrivalLabel = departure.isRealTime ? "Arrivée \(arrivalClockTime)" : "Prévu \(arrivalClockTime)"

        let punctuality: String
        if !hasLiveStatus {
            punctuality = "Théorique"
        } else if departure.isDelayIndeterminate || !departure.hasRealGtfsMatch {
            punctuality = "Écart inconnu"
        } else if effectiveDelay > 0 {
            punctuality = "+\(effectiveDelay)min"
        } else if effectiveDelay < 0 {
            punctuality = "\(effectiveDelay)min"
        } else {
            punctuality = "À l'heure"
        }

        return FormattedDepartureTiming(
            waitTimeText: waitText,
            arrivalLabelText: arrivalLabel,
            punctualityText: punctuality,
            effectiveDelayMinutes: effectiveDelay
        )
    }
}
