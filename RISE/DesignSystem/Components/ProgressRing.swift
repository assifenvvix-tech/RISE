import SwiftUI

/// Anneau de progression avec un contenu central (pourcentage, nombre de jours…).
struct ProgressRing<Label: View>: View {
    let progress: Double
    var tint: Color = RiseColor.accent
    var lineWidth: CGFloat = 8
    @ViewBuilder var label: Label

    private var clamped: Double { min(max(progress.isFinite ? progress : 0, 0), 1) }

    var body: some View {
        ZStack {
            Circle().stroke(RiseColor.surfaceMuted, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.6), value: clamped)
            label
        }
    }
}

#Preview {
    ProgressRing(progress: 0.64, tint: RiseColor.recovery) {
        Text("64 %").font(.riseAmountSmall)
    }
    .frame(width: 96, height: 96)
    .padding()
}
