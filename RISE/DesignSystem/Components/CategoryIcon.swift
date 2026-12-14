import SwiftUI

/// Pastille d'icône de catégorie.
struct CategoryIcon: View {
    let systemImage: String
    var tint: Color = RiseColor.accent
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: Circle())
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack {
        CategoryIcon(systemImage: "cart")
        CategoryIcon(systemImage: "fuelpump", tint: RiseColor.gold)
        CategoryIcon(systemImage: "sportscourt", tint: RiseColor.recovery)
    }
}
