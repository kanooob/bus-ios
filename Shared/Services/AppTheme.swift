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

/// Icône vectorielle exacte `lucide-bus-front` fournie par l'utilisateur.
struct BusFrontIcon: View {
    var color: Color = IdelisPalette.primaryGreen
    var lineWidthRatio: CGFloat = 2.0 / 24.0

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let scale = s / 24.0
            let lw = max(1.5, s * lineWidthRatio)

            Path { p in
                // <path d="M4 6 2 7"/>
                p.move(to: CGPoint(x: 4 * scale, y: 6 * scale))
                p.addLine(to: CGPoint(x: 2 * scale, y: 7 * scale))
                // <path d="M10 6h4"/>
                p.move(to: CGPoint(x: 10 * scale, y: 6 * scale))
                p.addLine(to: CGPoint(x: 14 * scale, y: 6 * scale))
                // <path d="m22 7-2-1"/>
                p.move(to: CGPoint(x: 22 * scale, y: 7 * scale))
                p.addLine(to: CGPoint(x: 20 * scale, y: 6 * scale))
                // <rect width="16" height="16" x="4" y="3" rx="2"/>
                p.addRoundedRect(
                    in: CGRect(x: 4 * scale, y: 3 * scale, width: 16 * scale, height: 16 * scale),
                    cornerSize: CGSize(width: 2 * scale, height: 2 * scale)
                )
                // <path d="M4 11h16"/>
                p.move(to: CGPoint(x: 4 * scale, y: 11 * scale))
                p.addLine(to: CGPoint(x: 20 * scale, y: 11 * scale))
                // <path d="M8 15h.01"/>
                p.move(to: CGPoint(x: 8 * scale, y: 15 * scale))
                p.addLine(to: CGPoint(x: 8.01 * scale, y: 15 * scale))
                // <path d="M16 15h.01"/>
                p.move(to: CGPoint(x: 16 * scale, y: 15 * scale))
                p.addLine(to: CGPoint(x: 16.01 * scale, y: 15 * scale))
                // <path d="M6 19v2"/>
                p.move(to: CGPoint(x: 6 * scale, y: 19 * scale))
                p.addLine(to: CGPoint(x: 6 * scale, y: 21 * scale))
                // <path d="M18 21v-2"/>
                p.move(to: CGPoint(x: 18 * scale, y: 21 * scale))
                p.addLine(to: CGPoint(x: 18 * scale, y: 19 * scale))
            }
            .stroke(color, style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
            .frame(width: s, height: s)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
