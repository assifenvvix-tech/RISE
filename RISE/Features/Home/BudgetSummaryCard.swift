import SwiftUI

/// Carte principale : solde budgétaire restant, jauge, dépensé et budget du mois.
struct BudgetSummaryCard: View {
    let snapshot: HomeSnapshot

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard(padding: RiseSpacing.l) {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack {
                    Text("Reste à dépenser ce mois")
                        .font(.riseLabel)
                        .foregroundStyle(RiseColor.inkSecondary)
                    Spacer()
                    Text(snapshot.period.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(RiseColor.inkSecondary)
                }

                AmountText(
                    minorUnits: snapshot.remaining,
                    font: .riseHero,
                    color: snapshot.remaining < 0 ? RiseColor.critical : RiseColor.ink
                )

                if !snapshot.spendingShares.isEmpty {
                    VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                        Text(snapshot.sharesArePlanned ? "Mon budget prévu ce mois" : "Où part mon argent ce mois")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(RiseColor.inkSecondary)
                        CategoryBreakdownChart(shares: snapshot.spendingShares)
                    }
                    .padding(.vertical, RiseSpacing.xxs)
                }

                if snapshot.plannedBudget > 0 {
                    RiseProgressBar(value: snapshot.usageRatio, tint: RiseColor.usage(snapshot.usageRatio))
                        .padding(.vertical, RiseSpacing.xxs)

                    HStack(alignment: .top) {
                        metric(title: "Consommé", amount: snapshot.consumed, alignment: .leading)
                        Spacer()
                        metric(title: "Budget du mois", amount: snapshot.plannedBudget, alignment: .trailing)
                    }

                    if snapshot.remaining < 0 {
                        Label("Budget dépassé de \(MoneyFormatter.string(-snapshot.remaining, currency: currency))", systemImage: "exclamationmark.circle")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(RiseColor.critical)
                    }
                } else {
                    Text("Définis ton budget mensuel pour savoir ce qu'il te reste.")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func metric(title: String, amount: Int64, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(RiseColor.inkSecondary)
            AmountText(minorUnits: amount, font: .riseAmountSmall)
        }
    }
}
