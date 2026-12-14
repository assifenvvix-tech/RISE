import Foundation

/// Objectif d'épargne affiché dans l'onglet Objectifs.
struct GoalItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var systemImage: String
    var color: CategoryColorToken
    var saved: Int64
    var target: Int64
    var targetDate: Date?

    var progress: Double { target > 0 ? Double(saved) / Double(target) : 0 }
    var remaining: Int64 { max(target - saved, 0) }

    /// Versement mensuel nécessaire pour atteindre la cible à la date souhaitée.
    func monthlyNeeded(from now: Date = .now, calendar: Calendar = .rise) -> Int64? {
        guard let targetDate, remaining > 0 else { return nil }
        let months = calendar.dateComponents([.month], from: calendar.startOfMonth(for: now), to: calendar.startOfMonth(for: targetDate)).month ?? 0
        let count = Int64(max(months, 1))
        return (remaining + count - 1) / count
    }
}

/// Provision pour une dépense future (ex. loyer annuel).
struct ProvisionItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var systemImage: String
    /// Réserve actuelle : versements − paiements. Négative = à reconstituer.
    var reserve: Int64
    var totalAmount: Int64
    var monthlyAmount: Int64
    var dueDate: Date?

    var progress: Double { totalAmount > 0 ? Double(max(reserve, 0)) / Double(totalAmount) : 0 }
}

/// Tout ce qu'affiche l'onglet Objectifs.
struct GoalsSnapshot: Equatable {
    var goals: [GoalItem]
    var provisions: [ProvisionItem]

    static let empty = GoalsSnapshot(goals: [], provisions: [])

    var totalSaved: Int64 { goals.reduce(0) { $0 + $1.saved } }
}
