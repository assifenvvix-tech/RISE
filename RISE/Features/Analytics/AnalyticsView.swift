import SwiftData
import SwiftUI

/// Onglet Analyses, branché sur SwiftData.
struct AnalyticsTab: View {
    @State private var period = AnalysisPeriod(.month)

    var body: some View {
        NavigationStack {
            if LaunchOptions.useDemoData {
                AnalyticsView(snapshot: DemoData.analytics, period: $period)
            } else {
                AnalyticsScreen(period: $period)
            }
        }
    }
}

private struct AnalyticsScreen: View {
    @Binding var period: AnalysisPeriod

    @Query private var entries: [LedgerEntry]
    @Query private var categories: [BudgetCategory]
    @Query private var budgetLines: [BudgetLine]
    @Query private var goals: [SavingsGoal]

    var body: some View {
        AnalyticsView(
            snapshot: SnapshotBuilder().analytics(period: period, entries: entries, categories: categories, budgetLines: budgetLines, goals: goals),
            period: $period
        )
    }
}

/// Graphiques simples pour comprendre ses finances sur une période choisie.
struct AnalyticsView: View {
    let snapshot: AnalyticsSnapshot
    @Binding var period: AnalysisPeriod

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                PeriodPicker(period: $period, granularities: [.month, .year])

                if snapshot.isEmpty {
                    ContentUnavailableView {
                        Label("Pas encore de données", systemImage: "chart.xyaxis.line")
                    } description: {
                        Text("Tes graphiques apparaîtront dès les premières opérations enregistrées.")
                    }
                    .padding(.top, RiseSpacing.xxl)
                } else {
                    charts
                }
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle("Analyses")
    }

    @ViewBuilder
    private var charts: some View {
        if !snapshot.categoryShares.isEmpty {
            ChartCard(title: "Répartition des dépenses", subtitle: topCategoryText) {
                CategoryBreakdownChart(shares: snapshot.categoryShares)
            }
        }
        ChartCard(title: "Dépenses et revenus", subtitle: "Par mois") {
            MonthlySpendingChart(spending: snapshot.monthlySpending, income: snapshot.monthlyIncome)
        }
        if !snapshot.budgetComparisons.isEmpty {
            ChartCard(title: "Budget prévu et réel", subtitle: period.granularity == .year ? "Dernier mois de la période, par catégorie" : "Par catégorie") {
                BudgetVsActualChart(items: snapshot.budgetComparisons)
            }
        }
        ChartCard(title: "Épargne", subtitle: savingsText) {
            SavingsEvolutionChart(points: snapshot.savings)
        }
        if !snapshot.betting.isEmpty {
            ChartCard(title: "Addictions suivies", subtitle: bettingText) {
                BettingTrendChart(points: snapshot.betting)
            }
        }
        if !snapshot.goals.isEmpty {
            ChartCard(title: "Objectifs", subtitle: "Progression vers chaque cible") {
                GoalsProgressChart(goals: snapshot.goals)
            }
        }
    }

    private var topCategoryText: String? {
        guard let top = snapshot.categoryShares.max(by: { $0.amount < $1.amount }), snapshot.totalSpending > 0 else { return nil }
        let percent = Int((Double(top.amount) / Double(snapshot.totalSpending) * 100).rounded())
        return "\(top.name) représente \(percent) % de tes dépenses"
    }

    private var savingsText: String? {
        guard let first = snapshot.savings.first, let last = snapshot.savings.last, snapshot.savings.count > 1 else { return nil }
        let delta = last.value - first.value
        return "\(MoneyFormatter.string(delta, currency: currency, showSign: true)) sur la période"
    }

    private var bettingText: String? {
        guard snapshot.betting.count > 1 else { return nil }
        let recent = snapshot.betting.suffix(3).reduce(0) { $0 + $1.value }
        let earlier = snapshot.betting.prefix(3).reduce(0) { $0 + $1.value }
        guard earlier > 0 else { return nil }
        let change = Int((Double(recent - earlier) / Double(earlier) * 100).rounded())
        return change < 0 ? "Dépenses liées aux addictions en baisse de \(-change) % sur les 3 derniers mois" : "Dépenses liées aux addictions en hausse de \(change) % : un nouveau départ reste possible"
    }
}

#Preview {
    @Previewable @State var period = AnalysisPeriod(.year)
    NavigationStack { AnalyticsView(snapshot: DemoData.analytics, period: $period) }
}
