import Foundation

/// Ligne de l'historique des opérations.
struct EntryItem: Identifiable, Equatable {
    let id: UUID
    var title: String
    var categoryName: String
    var systemImage: String
    var color: CategoryColorToken
    var amount: Int64
    var kind: EntryKind
    var date: Date
}

/// Budget d'une catégorie et sa consommation sur la période.
struct CategoryBudgetItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var systemImage: String
    var color: CategoryColorToken
    var spent: Int64
    var budget: Int64

    var ratio: Double { budget > 0 ? Double(spent) / Double(budget) : 0 }
    var remaining: Int64 { budget - spent }
}

/// Tout ce qu'affiche l'onglet Dépenses pour une période.
struct ExpensesSnapshot: Equatable {
    var totalExpenses: Int64
    var totalIncome: Int64
    var entries: [EntryItem]
    var budgets: [CategoryBudgetItem]

    static let empty = ExpensesSnapshot(totalExpenses: 0, totalIncome: 0, entries: [], budgets: [])

    /// Opérations regroupées par jour, du plus récent au plus ancien.
    var entriesByDay: [(day: Date, entries: [EntryItem])] {
        let calendar = Calendar.rise
        let groups = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        return groups
            .map { (day: $0.key, entries: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }
}
