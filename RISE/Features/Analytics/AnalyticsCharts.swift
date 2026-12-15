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

/// Évolution de l'épargne totale.
struct SavingsEvolutionChart: View {
    let points: [MonthlyValue]

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        Chart(points) { point in
            AreaMark(x: .value("Mois", point.month, unit: .month), y: .value("Épargne", major(point.value, currency)))
                .foregroundStyle(LinearGradient(colors: [RiseColor.accent.opacity(0.25), RiseColor.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Mois", point.month, unit: .month), y: .value("Épargne", major(point.value, currency)))
                .foregroundStyle(RiseColor.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.monotone)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
            }
        }
        .chartYAxis { compactAmountAxis(currency) }
        .frame(height: 160)
    }
}

/// Budget prévu comparé à la dépense réelle, par catégorie.
struct BudgetVsActualChart: View {
    let items: [BudgetComparison]

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        Chart {
            ForEach(items) { item in
                BarMark(x: .value("Montant", major(item.planned, currency)), y: .value("Catégorie", item.name))
                    .foregroundStyle(by: .value("Type", "Prévu"))
                    .position(by: .value("Type", "Prévu"))
                    .cornerRadius(3)
                BarMark(x: .value("Montant", major(item.actual, currency)), y: .value("Catégorie", item.name))
                    .foregroundStyle(by: .value("Type", "Réel"))
                    .position(by: .value("Type", "Réel"))
                    .cornerRadius(3)
            }
        }
        .chartForegroundStyleScale(["Prévu": RiseColor.inkSecondary.opacity(0.3), "Réel": RiseColor.accent])
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(RiseColor.separator)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(MoneyFormatter.compact(Int64(amount) * currency.minorUnitsPerMajor, currency: currency))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .frame(height: CGFloat(max(items.count, 1)) * 44 + 40)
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

/// Progression de chaque objectif, en pourcentage.
struct GoalsProgressChart: View {
    let goals: [GoalItem]

    var body: some View {
        Chart(goals) { goal in
            BarMark(xStart: .value("Début", 0.0), xEnd: .value("Cible", 100.0), y: .value("Objectif", goal.name))
                .foregroundStyle(RiseColor.surfaceMuted)
                .cornerRadius(4)
            BarMark(xStart: .value("Début", 0.0), xEnd: .value("Progression", min(goal.progress, 1) * 100), y: .value("Objectif", goal.name))
                .foregroundStyle(goal.color.color)
                .cornerRadius(4)
                .annotation(position: .trailing, alignment: .leading) {
                    Text("\(Int((goal.progress * 100).rounded())) %")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RiseColor.inkSecondary)
                }
        }
        .chartXScale(domain: 0.0...115.0)
        .chartXAxis(.hidden)
        .frame(height: CGFloat(max(goals.count, 1)) * 40 + 10)
    }
}
