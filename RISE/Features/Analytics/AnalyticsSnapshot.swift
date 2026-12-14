import Foundation

/// Part d'une catégorie dans les dépenses de la période.
struct CategoryShare: Identifiable, Equatable {
    let id: UUID
    var name: String
    var color: CategoryColorToken
    var amount: Int64
}

/// Valeur mensuelle (dépenses, épargne, paris…).
struct MonthlyValue: Identifiable, Equatable {
    var month: Date
    var value: Int64
    var id: Date { month }
}

/// Budget prévu et dépense réelle d'une catégorie.
struct BudgetComparison: Identifiable, Equatable {
    let id: UUID
    var name: String
    var planned: Int64
    var actual: Int64
}

/// Tout ce qu'affiche l'onglet Analyses pour une période.
struct AnalyticsSnapshot: Equatable {
    var categoryShares: [CategoryShare]
    var monthlySpending: [MonthlyValue]
    var monthlyIncome: [MonthlyValue]
    var savings: [MonthlyValue]
    var budgetComparisons: [BudgetComparison]
    var betting: [MonthlyValue]
    var goals: [GoalItem]

    static let empty = AnalyticsSnapshot(
        categoryShares: [], monthlySpending: [], monthlyIncome: [], savings: [],
        budgetComparisons: [], betting: [], goals: []
    )

    var isEmpty: Bool { categoryShares.isEmpty && monthlySpending.isEmpty && savings.isEmpty }
    var totalSpending: Int64 { categoryShares.reduce(0) { $0 + $1.amount } }
}
