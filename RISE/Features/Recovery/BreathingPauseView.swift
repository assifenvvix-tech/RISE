import SwiftUI

/// Pause guidée : respiration lente (4 s inspiration, 6 s expiration) avec compte à rebours.
struct BreathingPauseView: View {
    var duration: Int = 60
    var title = "Prends une minute"
    let onFinished: (_ completed: Bool) -> Void

    @State private var remaining: Int
    @State private var isInhaling = true

    init(duration: Int = 60, title: String = "Prends une minute", onFinished: @escaping (_ completed: Bool) -> Void) {
        self.duration = duration
        self.title = title
        self.onFinished = onFinished
        _remaining = State(initialValue: duration)
    }

    var body: some View {
        VStack(spacing: RiseSpacing.xl) {
            VStack(spacing: RiseSpacing.xs) {
                Text(title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(RiseColor.ink)
                Text("Une envie monte, puis redescend. Respire avec le cercle et laisse-la passer.")
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .multilineTextAlignment(.center)
            }

            ZStack {
                Circle()
                    .fill(RiseColor.recovery.opacity(0.12))
                    .frame(width: 230, height: 230)
                Circle()
                    .fill(RiseColor.recovery.opacity(0.28))
                    .frame(width: 230, height: 230)
                    .scaleEffect(isInhaling ? 1 : 0.55)
                VStack(spacing: 4) {
                    Text(isInhaling ? "Inspire" : "Expire")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("\(remaining) s")
                        .font(.riseAmountSmall)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .contentTransition(.numericText(countsDown: true))
                }
            }
            .accessibilityElement(children: .combine)

            Button(remaining > 0 ? "Je me sens prêt à continuer" : "Continuer") {
                onFinished(remaining == 0)
            }
            .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
        }
        .task { await breathe() }
        .task { await countDown() }
    }

    private func breathe() async {
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 4)) { isInhaling = true }
            try? await Task.sleep(for: .seconds(4))
            withAnimation(.easeInOut(duration: 6)) { isInhaling = false }
            try? await Task.sleep(for: .seconds(6))
        }
    }

    private func countDown() async {
        while remaining > 0 && !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            withAnimation { remaining -= 1 }
        }
        if remaining == 0 && !Task.isCancelled {
            Haptics.success()
        }
    }
}
