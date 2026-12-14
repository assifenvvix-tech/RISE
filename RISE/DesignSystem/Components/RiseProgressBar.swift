import SwiftUI

/// Jauge horizontale. `value` est un ratio : 0,5 = 50 %. Au-delà de 1, la jauge reste pleine.
struct RiseProgressBar: View {
    let value: Double
    var tint: Color = RiseColor.accent
    var height: CGFloat = 8

    private var clamped: Double { min(max(value.isFinite ? value : 0, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(RiseColor.surfaceMuted)
                Capsule()
                    .fill(tint)
                    .frame(width: max(clamped > 0 ? height : 0, proxy.size.width * clamped))
            }
        }
        .frame(height: height)
        .animation(.smooth(duration: 0.5), value: clamped)
        .accessibilityElement()
        .accessibilityValue("\(Int((value.isFinite ? value : 0) * 100)) %")
    }
}

#Preview {
    VStack(spacing: 16) {
        RiseProgressBar(value: 0.3)
        RiseProgressBar(value: 0.9, tint: RiseColor.warning)
        RiseProgressBar(value: 1.2, tint: RiseColor.critical)
    }
    .padding()
}
