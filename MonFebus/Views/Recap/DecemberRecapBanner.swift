import SwiftUI

struct DecemberRecapBanner: View {
    let year: Int
    let openingsCount: Int
    let favoriteLine: RankedLineStat?
    let isDarkTheme: Bool
    let onOpenRecap: () -> Void
    let onDismiss: () -> Void

    private var lineColor: Color {
        guard let hex = favoriteLine?.colorHex else { return IdelisPalette.idelisGold }
        return Color(hex: hex, default: IdelisPalette.idelisGold)
    }

    private var lineTextColor: Color {
        guard let hex = favoriteLine?.textColorHex else { return IdelisPalette.sketchBlack }
        return Color(hex: hex, default: IdelisPalette.sketchBlack)
    }

    private var titleColor: Color {
        isDarkTheme ? .white : Color(hex: "0F172A")
    }

    private var subtitleColor: Color {
        isDarkTheme ? Color(hex: "CBD5E1") : Color(hex: "475569")
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpenRecap) {
                HStack(spacing: 12) {
                    if let fav = favoriteLine {
                        LineIconBadge(
                            lineRef: fav.lineRef,
                            iconUrl: fav.iconUrl,
                            routeColorHex: fav.colorHex,
                            routeTextColorHex: fav.textColorHex,
                            size: 42
                        )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(lineColor.opacity(0.25))
                                .frame(width: 42, height: 42)
                            Image(systemName: "sparkles")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(isDarkTheme ? .white : Color(hex: "1E293B"))
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Votre Récap \(String(year)) est disponible")
                            .font(IdelisFont.title(14, weight: .bold))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)

                        Text(openingsCount > 0
                             ? "\(openingsCount) ouverture\(openingsCount > 1 ? "s" : "") • Voir vos trajets Idelis"
                             : "Découvrez vos trajets et lignes de l'année")
                            .font(IdelisFont.body(11.5))
                            .foregroundStyle(subtitleColor)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 2) {
                        Text("Voir")
                            .font(IdelisFont.label(12, weight: .bold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(lineTextColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(lineColor)
                    .clipShape(Capsule())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onDismiss) {
                ZStack {
                    Circle()
                        .fill(subtitleColor.opacity(0.14))
                        .frame(width: 24, height: 24)
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(subtitleColor)
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Masquer la carte récap")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: isDarkTheme
                    ? [lineColor.opacity(0.28), Color(hex: "152036")]
                    : [lineColor.opacity(0.20), IdelisPalette.idelisT1Blue.opacity(0.10)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(lineColor.opacity(isDarkTheme ? 0.45 : 0.55), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}
