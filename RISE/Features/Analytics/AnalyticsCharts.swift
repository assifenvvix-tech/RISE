import Charts
import SwiftUI

/// Carte de graphique : titre, sous-titre (le constat), graphique.
struct ChartCard<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.riseCardTitle)
                        .foregroundStyle(RiseColor.ink)
                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                content
            }
        }
    }
}

/// Axe des montants en format court (« 200 k »).
func compactAmountAxis(_ currency: Currency) -> some AxisContent {
    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
        AxisGridLine().foregroundStyle(RiseColor.separator)
        AxisValueLabel {
            if let amount = value.as(Double.self) {
                Text(MoneyFormatter.compact(Int64(amount) * currency.minorUnitsPerMajor, currency: currency))
                    .font(.caption2)
            }
        }
    }
}

private func major(_ minorUnits: Int64, _ currency: Currency) -> Double {
    Double(minorUnits) / Double(currency.minorUnitsPerMajor)
}

/// Répartition des dépenses par catégorie (anneau + légende).
struct CategoryBreakdownChart: View {
    let shares: [CategoryShare]

    @Environment(\.riseCurrency) private var currency

    private var total: Int64 { shares.reduce(0) { $0 + $1.amount } }
    private var sorted: [CategoryShare] { shares.sorted { $0.amount > $1.amount } }

    var body: some View {
        HStack(alignment: .center, spacing: RiseSpacing.m) {
            Chart(sorted) { share in
                SectorMark(
                    angle: .value("Montant", major(share.amount, currency)),
                    innerRadius: .ratio(0.64),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(share.color.color)
            }
            .frame(width: 128, height: 128)
            .overlay {
                VStack(spacing: 0) {
                    Text(MoneyFormatter.compact(total, currency: currency))
                        .font(.riseAmountSmall)
                        .foregroundStyle(RiseColor.ink)
                    Text(currency.symbol)
                        .font(.caption2)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(sorted.prefix(6)) { share in
                    HStack(spacing: 6) {
                        Circle().fill(share.color.color).frame(width: 8, height: 8)
                        Text(share.name)
                            .font(.caption)
                            .foregroundStyle(RiseColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(total > 0 ? "\(Int((Double(share.amount) / Double(total) * 100).rounded())) %" : "–")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(RiseColor.inkSecondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }
}

/// Dépenses et revenus par mois.
struct MonthlySpendingChart: View {
    let spending: [MonthlyValue]
    let income: [MonthlyValue]

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        Chart {
            ForEach(income) { point in
                BarMark(x: .value("Mois", point.month, unit: .month), y: .value("Montant", major(point.value, currency)))
                    .foregroundStyle(by: .value("Type", "Revenus"))
                    .position(by: .value("Type", "Revenus"))
                    .cornerRadius(3)
            }
            ForEach(spending) { point in
                BarMark(x: .value("Mois", point.month, unit: .month), y: .value("Montant", major(point.value, currency)))
                    .foregroundStyle(by: .value("Type", "Dépenses"))
                    .position(by: .value("Type", "Dépenses"))
                    .cornerRadius(3)
            }
        }
        .chartForegroundStyleScale(["Revenus": RiseColor.accent.opacity(0.35), "Dépenses": RiseColor.accent])
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
            }
        }
        .chartYAxis { compactAmountAxis(currency) }
        .chartLegend(position: .top, alignment: .leading)
        .frame(height: 190)
    }
}

/// Mises de paris sportifs par mois.
struct BettingTrendChart: View {
    let points: [MonthlyValue]

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        Chart(points) { point in
            BarMark(x: .value("Mois", point.month, unit: .month), y: .value("Dépenses", major(point.value, currency)))
                .foregroundStyle(RiseColor.recovery)
                .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
            }
        }
        .chartYAxis { compactAmountAxis(currency) }
        .frame(height: 150)
    }
}
