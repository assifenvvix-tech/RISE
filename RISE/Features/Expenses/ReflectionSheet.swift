import SwiftUI

/// Moment de réflexion déclenché par un seuil d'alerte.
/// « Annuler » est toujours disponible ; « Continuer » s'active après la durée choisie.
struct ReflectionSheet: View {
    let amount: Int64
    let categoryName: String
    let rule: AlertRuleValue
    let onContinue: () -> Void
    let onCancel: () -> Void

    @Environment(\.riseCurrency) private var currency
    @State private var remaining: Int

    init(amount: Int64, categoryName: String, rule: AlertRuleValue, onContinue: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.amount = amount
        self.categoryName = categoryName
        self.rule = rule
        self.onContinue = onContinue
        self.onCancel = onCancel
        _remaining = State(initialValue: max(0, min(rule.reflectionSeconds, 60)))
    }

    private var progress: Double {
        rule.reflectionSeconds > 0 ? 1 - Double(remaining) / Double(rule.reflectionSeconds) : 1
    }

    var body: some View {
        VStack(spacing: RiseSpacing.l) {
            ProgressRing(progress: progress, tint: RiseColor.warning, lineWidth: 6) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(RiseColor.warning)
            }
            .frame(width: 84, height: 84)
            .padding(.top, RiseSpacing.l)

            VStack(spacing: RiseSpacing.xs) {
                Text("Un instant de réflexion")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(RiseColor.ink)
                Text("\(MoneyFormatter.string(amount, currency: currency)) · \(categoryName)")
                    .font(.headline)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .monospacedDigit()
                Text(rule.message)
                    .font(.body)
                    .foregroundStyle(RiseColor.ink)
                    .multilineTextAlignment(.center)
                    .padding(.top, RiseSpacing.xs)
                Text("Ton seuil d'alerte : \(MoneyFormatter.string(rule.amount, currency: currency))")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
            }
            .padding(.horizontal, RiseSpacing.l)

            Spacer(minLength: 0)

            VStack(spacing: RiseSpacing.s) {
                Button(action: onCancel) {
                    Text("Ne pas enregistrer")
                }
                .buttonStyle(.risePrimary)

                Button(action: onContinue) {
                    Text(remaining > 0 ? "Continuer dans \(remaining) s" : "Continuer quand même")
                        .monospacedDigit()
                }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.inkSecondary))
                .disabled(remaining > 0)
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.m)
        }
        .background(RiseColor.background)
        .interactiveDismissDisabled()
        .task {
            while remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                remaining -= 1
            }
        }
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        ReflectionSheet(
            amount: 50_000, categoryName: "Shopping",
            rule: AlertRuleValue(id: UUID(), amount: 30_000, isEnabled: true, appliesToAllCategories: true, categoryIDs: [], reflectionSeconds: 10, message: AlertRule.defaultMessage),
            onContinue: {}, onCancel: {}
        )
        .presentationDetents([.large])
    }
}
