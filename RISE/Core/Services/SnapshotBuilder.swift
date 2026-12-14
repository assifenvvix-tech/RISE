import Foundation

/// Transforme les données SwiftData en instantanés affichables par les écrans.
/// Tous les calculs passent par BudgetCalculator.
struct SnapshotBuilder {
    var calculator = BudgetCalculator()
    var calendar: Calendar { calculator.calendar }

    // MARK: Opérations

    func entryItem(_ entry: LedgerEntry) -> EntryItem {
        let fallbackName = entry.category?.name ?? entry.goal?.name ?? entry.provision?.name ?? entry.kind.label
        let color: CategoryColorToken = entry.category?.color ?? entry.goal?.color ?? (entry.provision != nil ? .gold : .slate)
        return EntryItem(
            id: entry.uuid,
            title: entry.title.isEmpty ? fallbackName : entry.title,
            categoryName: fallbackName,
            systemImage: entry.category?.symbolName ?? entry.provision?.symbolName ?? entry.goal?.symbolName ?? "circle.dashed",
            color: color,
            amount: entry.amount,
            kind: entry.kind,
            date: entry.date
        )
    }

    // MARK: Dépenses

    func expenses(
        period: AnalysisPeriod,
        entries: [LedgerEntry],
        categories: [BudgetCategory],
        budgetLines: [BudgetLine],
        budgetMonth: Date = .now
    ) -> ExpensesSnapshot {
        let interval = period.interval(in: calendar)
        let inPeriod = entries.filter { $0.date >= interval.start && $0.date < interval.end }
        let summary = calculator.periodSummary(inPeriod.map(\.value))
        return ExpensesSnapshot(
            totalExpenses: summary.currentSpending,
            totalIncome: summary.income,
            entries: inPeriod.map(entryItem),
            budgets: categoryBudgets(month: budgetMonth, entries: entries, categories: categories, budgetLines: budgetLines)
        )
    }

    /// Budget et consommation de chaque catégorie de dépense active pour un mois.
    func categoryBudgets(month: Date, entries: [LedgerEntry], categories: [BudgetCategory], budgetLines: [BudgetLine]) -> [CategoryBudgetItem] {
        let monthKey = calendar.monthKey(for: month)
        let lines = budgetLines.compactMap(\.value)
        let interval = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 0)
        let spending = calculator.spendingByCategory(entries.map(\.value), in: interval)
        return categories
            .filter { !$0.isArchived && $0.kind == .expense && $0.role != .savings }
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { category in
                CategoryBudgetItem(
                    id: category.uuid,
                    name: category.name,
                    systemImage: category.symbolName,
                    color: category.color,
                    spent: spending[category.uuid] ?? 0,
                    budget: calculator.budgetAmount(categoryID: category.uuid, monthKey: monthKey, lines: lines)
                )
            }
    }
}
