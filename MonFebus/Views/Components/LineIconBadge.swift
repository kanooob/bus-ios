import SwiftUI

struct LineIconBadge: View {
    let lineRef: String
    let iconUrl: String?
    let routeColorHex: String
    let routeTextColorHex: String
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            if let iconUrl, let url = URL(string: iconUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(width: size, height: size)
                            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                    default:
                        fallbackBadge
                    }
                }
            } else {
                fallbackBadge
            }
        }
        .frame(width: size, height: size)
    }

    private var fallbackBadge: some View {
        let displayCode = lineRef.uppercased() == "FEBUS" || lineRef.uppercased() == "FÉBUS" ? "F" : lineRef.uppercased()
        return RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Color(hex: routeColorHex))
            .overlay(
                Text(displayCode)
                    .font(.system(size: displayCode.count > 2 ? size * 0.30 : size * 0.42, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: routeTextColorHex))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.horizontal, 3)
            )
    }
}
