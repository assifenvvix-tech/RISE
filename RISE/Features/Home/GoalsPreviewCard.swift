import SwiftUI

/// Progression des objectifs principaux (trois au maximum).
struct GoalsPreviewCard: View {
    let goals: [GoalProgressItem]

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Objectifs")
            RiseCard {
                if goals.isEmpty {
                    HStack(spacing: RiseSpacing.s) {
                        CategoryIcon(systemImage: "target")
                        Text("Crée un premier objectif d'épargne pour suivre ta progression.")
                            .font(.subheadline)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                } else {
                    VStack(spacing: RiseSpacing.m) {
                        ForEach(goals.prefix(3)) { goal in
                            row(goal)
                        }
                    }
                }
            }
        }
    }

    private func row(_ goal: GoalProgressItem) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: goal.systemImage, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("\(MoneyFormatter.string(goal.saved, currency: currency)) sur \(MoneyFormatter.string(goal.target, currency: currency))")
                        .font(.caption)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                }
                Spacer()
                Text("\(Int((min(goal.progress, 9.99) * 100).rounded())) %")
                    .font(.riseAmountSmall)
                    .foregroundStyle(RiseColor.ink)
            }
            RiseProgressBar(value: goal.progress, height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    GoalsPreviewCard(goals: HomeSnapshot.preview.goals)
        .padding()
        .background(RiseColor.background)
}
