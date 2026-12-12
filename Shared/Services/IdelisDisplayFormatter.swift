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

enum IdelisThemeColors {
    static let primaryGreen = Color(hex: "8C935D")
    static let idelisGold = Color(hex: "FFC107")
    static let statusGreen = Color(hex: "2E7D32")
    static let statusDelayed = Color(hex: "E50914")
    static let statusEarly = Color(hex: "0288D1")
    static let statusTheoretical = Color(hex: "757575")
    static let transitDarkBg = Color(hex: "0C1017")
    static let transitSurface = Color(hex: "141B26")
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
        "COXI", "T1", "T2", "T3", "T4", "L1", "L2",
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
        if upper == "F" || upper == "FEBUS" || upper == "FÉBUS" {
            return "Fébus"
        }
        if upper == "COXI" || upper == "COXITIS" {
            return "Coxitis"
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
        if knownAcronyms.contains(upper) {
            return hasTrailingDot ? "\(upper)." : upper
        }

        let lowerFolded = core.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR")).lowercased()
        if allowLowerConnector && !isFirstToken && lowercaseConnectors.contains(core.lowercased()) {
            return hasTrailingDot ? "\(core.lowercased())." : core.lowercased()
        }

        let corrected = accentCorrections[lowerFolded] ?? core.lowercased()
        let capitalized = corrected.prefix(1).uppercased() + corrected.dropFirst()
        return hasTrailingDot ? "\(capitalized)." : capitalized
    }

    static func resolveDepartureTiming(departure: DepartureComparison, showSimulatedDelays: Bool = false) -> FormattedDepartureTiming {
        let waitText: String
        if departure.minutesUntilDeparture <= 0 {
            waitText = departure.isRealTime ? "Imminent" : "Maintenant"
        } else {
            waitText = "Dans \(departure.minutesUntilDeparture) min"
        }

        let arrivalTime = departure.expectedDepartureTimeFormatted ?? departure.aimedDepartureTimeFormatted
        let arrivalLabel = "À \(arrivalTime)"

        let effectiveDelay = departure.delayMinutes
        let punctuality: String
        if !departure.isRealTime && !showSimulatedDelays {
            punctuality = "Théorique"
        } else if departure.isDelayIndeterminate {
            punctuality = "Temps réel"
        } else if effectiveDelay > 0 {
            punctuality = "+\(effectiveDelay) min"
        } else if effectiveDelay < 0 {
            punctuality = "\(effectiveDelay) min"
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
