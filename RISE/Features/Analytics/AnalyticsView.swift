import SwiftData
import SwiftUI

/// Bilan branché sur SwiftData (section de l'onglet Argent).
struct AnalyticsScreen: View {
    @Binding var period: AnalysisPeriod
    var moneySection: Binding<MoneySection>? = nil

    @Query private var entries: [LedgerEntry]
    @Query private var categories: [BudgetCategory]
    @Query private var budgetLines: [BudgetLine]
    @Query private var goals: [SavingsGoal]

    var body: some View {
        AnalyticsView(
            snapshot: SnapshotBuilder().analytics(period: period, entries: entries, categories: categories, budgetLines: budgetLines, goals: goals),
            period: $period,
            moneySection: moneySection
        )
    }
}

/// Bilan : deux graphiques essentiels (où part l'argent, évolution par mois), plus les addictions s'il y en a.
struct AnalyticsView: View {
    let snapshot: AnalyticsSnapshot
    @Binding var period: AnalysisPeriod
    var moneySection: Binding<MoneySection>? = nil


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                if let moneySection { MoneySectionPicker(selection: moneySection) }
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
        if !snapshot.betting.isEmpty {
            ChartCard(title: "Addictions suivies", subtitle: bettingText) {
                BettingTrendChart(points: snapshot.betting)
            }
        }
    }

    private var topCategoryText: String? {
        guard let top = snapshot.categoryShares.max(by: { $0.amount < $1.amount }), snapshot.totalSpending > 0 else { return nil }
        let percent = Int((Double(top.amount) / Double(snapshot.totalSpending) * 100).rounded())
        return "\(top.name) représente \(percent) % de tes dépenses"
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
