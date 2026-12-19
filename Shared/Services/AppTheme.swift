import SwiftUI

enum IdelisFont {
    static let exo2Name = "Exo 2"
    static let ubuntuName = "Ubuntu"

    static func title(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .custom(exo2Name, size: size).weight(weight)
    }

    static func label(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .custom(exo2Name, size: size).weight(weight)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom(ubuntuName, size: size).weight(weight)
    }
}

enum IdelisPalette {
    // Palette Principale & Identité Idelis
    static let primaryGreen = Color(hex: "8C935D")
    static let primaryContainerLight = Color(hex: "EFF1E6")
    static let sketchBlack = Color(hex: "111111")
    static let sketchWhite = Color(hex: "FFFFFF")
    static let sketchDivider = Color(hex: "222222")

    // Palette Panneau Sombre alternatif
    static let transitDarkBg = Color(hex: "0C1017")
    static let transitSurface = Color(hex: "141B26")
    static let transitSurfaceVariant = Color(hex: "1C2636")
    static let transitCardBorder = Color(hex: "2A3A52")

    // Couleurs officielles des lignes Idelis
    static let idelisGold = Color(hex: "FFC107")
    static let idelisT1Blue = Color(hex: "0288D1")
    static let idelisT2Orange = Color(hex: "E64A19")
    static let idelisT3Green = Color(hex: "2E7D32")
    static let idelisT4Purple = Color(hex: "8E24AA")
    static let idelisL5Cyan = Color(hex: "0097A7")

    // Statuts Ponctualité
    static let statusGreen = Color(hex: "2E7D32")
    static let statusGreenDark = Color(hex: "4ADE80")
    static let statusDelayed = Color(hex: "D32F2F")
    static let statusDelayedDark = Color(hex: "F87171")
    static let statusEarly = Color(hex: "0288D1")
    static let statusEarlyDark = Color(hex: "38BDF8")
    static let statusTheoretical = Color(hex: "757575")
    static let statusTheoreticalDark = Color(hex: "9CA3AF")

    static func background(dark: Bool) -> Color {
        dark ? transitDarkBg : sketchWhite
    }

    static func surface(dark: Bool) -> Color {
        dark ? transitSurface : sketchWhite
    }

    static func surfaceVariant(dark: Bool) -> Color {
        dark ? transitSurfaceVariant : Color(hex: "F7F7F7")
    }

    static func surfaceContainerLow(dark: Bool) -> Color {
        dark ? Color(hex: "1C2636") : Color(hex: "F6F6F6")
    }

    static func onSurface(dark: Bool) -> Color {
        dark ? Color(hex: "F0F4F8") : sketchBlack
    }

    static func onSurfaceVariant(dark: Bool) -> Color {
        dark ? Color(hex: "A0B0C4") : Color(hex: "555555")
    }

    static func primaryContainer(dark: Bool) -> Color {
        dark ? transitSurfaceVariant : primaryContainerLight
    }

    static func divider(dark: Bool) -> Color {
        dark ? Color(hex: "262C36") : Color(hex: "E5E7EB")
    }

    static func outline(dark: Bool) -> Color {
        dark ? transitCardBorder : Color(hex: "E0E0E0")
    }
}
