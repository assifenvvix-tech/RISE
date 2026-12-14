import Foundation

/// Agrégats pour l'onglet Analyses.
extension SnapshotBuilder {
    /// Mois affichés dans les graphiques d'évolution : les 12 mois de l'année choisie,
    /// ou les 6 mois se terminant au mois choisi.
    func chartMonths(for period: AnalysisPeriod) -> [Date] {
        let interval = period.interval(in: calendar)
        switch period.granularity {
        case .year:
            return (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: interval.start) }
        default:
            let start = calendar.startOfMonth(for: interval.start)
            return (-5...0).compactMap { calendar.date(byAdding: .month, value: $0, to: start) }
        }
    }

    func analytics(
        period: AnalysisPeriod,
        entries: [LedgerEntry],
        categories: [BudgetCategory],
        budgetLines: [BudgetLine],
        goals: [SavingsGoal],
        now: Date = .now
    ) -> AnalyticsSnapshot {
        let values = entries.map(\.value)
        guard !values.isEmpty else { return .empty }
        let interval = period.interval(in: calendar)
        let byID = Dictionary(uniqueKeysWithValues: categories.map { ($0.uuid, $0) })

        // Répartition des dépenses de la période.
        let spending = calculator.spendingByCategory(values, in: interval)
        let shares = spending.compactMap { id, amount -> CategoryShare? in
            guard let category = byID[id], amount > 0 else { return nil }
            return CategoryShare(id: id, name: category.name, color: category.color, amount: amount)
        }

        // Évolutions mensuelles.
        let months = chartMonths(for: period)
        let goalsInitial = goals.reduce(0) { $0 + $1.initialAmount }
        var monthlySpending: [MonthlyValue] = []
        var monthlyIncome: [MonthlyValue] = []
        var savings: [MonthlyValue] = []
        var betting: [MonthlyValue] = []
        for month in months where month <= now {
            guard let range = calendar.dateInterval(of: .month, for: month) else { continue }
            let summary = calculator.periodSummary(calculator.entries(values, in: range))
            monthlySpending.append(MonthlyValue(month: month, value: summary.currentSpending))
            monthlyIncome.append(MonthlyValue(month: month, value: summary.income))
            betting.append(MonthlyValue(month: month, value: summary.bettingSpending))
            savings.append(MonthlyValue(month: month, value: calculator.totalSavings(entries: values, goalsInitialAmount: goalsInitial, before: range.end)))
        }

        // Budget prévu et réel : mois choisi, ou dernier mois écoulé de l'année choisie.
        let comparisonMonth = period.granularity == .year ? min(now, interval.end.addingTimeInterval(-1)) : interval.start
        let comparisons = categoryBudgets(month: comparisonMonth, entries: entries, categories: categories, budgetLines: budgetLines)
            .filter { $0.budget > 0 || $0.spent > 0 }
            .map { BudgetComparison(id: $0.id, name: $0.name, planned: $0.budget, actual: $0.spent) }

        return AnalyticsSnapshot(
            categoryShares: shares,
            monthlySpending: monthlySpending,
            monthlyIncome: monthlyIncome,
            savings: savings,
            budgetComparisons: comparisons,
            betting: betting.contains { $0.value > 0 } ? betting : [],
            goals: goals.filter { !$0.isArchived }.map(goalItem)
        )
    }
}
