import SwiftUI

struct LineIconBadge: View {
    let lineRef: String
    let iconUrl: String?
    let routeColorHex: String
    let routeTextColorHex: String
    var size: CGFloat = 46

    private var cornerRadius: CGFloat { size * 0.22 }

    var body: some View {
        ZStack {
            if let iconUrl, !iconUrl.isEmpty, let url = URL(string: iconUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(width: size, height: size)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    case .failure:
                        fallbackBadge
                    case .empty:
                        fallbackBadge
                    @unknown default:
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
        let upper = lineRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let displayCode = (upper == "FEBUS" || upper == "FÉBUS") ? "F" : (upper == "COXITIS" ? "COXI" : upper)
        let fontSize: CGFloat = {
            if displayCode.count >= 4 { return size * 0.25 }
            if displayCode.count == 3 { return size * 0.30 }
            if displayCode.count == 2 { return size * 0.38 }
            return size * 0.44
        }()

        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(hex: routeColorHex))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.black.opacity(0.08), lineWidth: 0.75)
            )
            .overlay(
                Text(displayCode)
                    .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: routeTextColorHex))
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .padding(.horizontal, 2)
            )
    }
}
