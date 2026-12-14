import SwiftUI

/// Conteneur de base : fond de surface, coins arrondis continus, filet discret.
struct RiseCard<Content: View>: View {
    var padding: CGFloat = RiseSpacing.m
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous)
                    .fill(RiseColor.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous)
                    .strokeBorder(RiseColor.separator.opacity(0.7), lineWidth: 0.5)
            )
    }
}

#Preview {
    RiseCard {
        Text("Carte RISE")
    }
    .padding()
    .background(RiseColor.background)
}
