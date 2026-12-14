import SwiftUI

/// Budget d'une catégorie : consommé, budget, reste et jauge colorée selon l'usage.
struct CategoryBudgetRow: View {
    let item: CategoryBudgetItem

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: item.systemImage, tint: item.color.color, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text(item.budget > 0
                        ? "\(MoneyFormatter.string(item.spent, currency: currency)) sur \(MoneyFormatter.string(item.budget, currency: currency))"
                        : "\(MoneyFormatter.string(item.spent, currency: currency)) dépensés · pas de budget")
                        .font(.caption)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                }
                Spacer()
                if item.budget > 0 {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(MoneyFormatter.string(abs(item.remaining), currency: currency))
                            .font(.riseAmountSmall)
                            .foregroundStyle(item.remaining < 0 ? RiseColor.critical : RiseColor.ink)
                        Text(item.remaining < 0 ? "dépassé" : "restant")
                            .font(.caption2)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                } else {
                    Text("Définir")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(RiseColor.accent)
                }
            }
            if item.budget > 0 {
                RiseProgressBar(value: item.ratio, tint: RiseColor.usage(item.ratio), height: 6)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
