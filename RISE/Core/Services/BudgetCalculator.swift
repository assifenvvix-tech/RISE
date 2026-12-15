import Foundation

/// Vue « valeur » d'une opération, indépendante de SwiftData (calculs testables).
struct EntryValue: Equatable, Sendable {
    var amount: Int64
    var kind: EntryKind
    var date: Date
    var categoryID: UUID?
    var categoryRole: CategoryRole?
    var goalID: UUID?
    var provisionID: UUID?
}

/// Vue « valeur » d'une ligne de budget.
struct BudgetLineValue: Equatable, Sendable {
    var categoryID: UUID
    var amount: Int64
    var startMonth: String
}

/// Vue « valeur » d'une provision.
struct ProvisionValue: Equatable, Sendable {
    var id: UUID
    var monthlyAmount: Int64
    var startMonth: String
    var isArchived: Bool
}

/// Résumé financier d'un mois.
struct MonthSummary: Equatable, Sendable {
    var income: Int64 = 0
    /// Dépenses courantes, paris inclus, hors paiements de provisions.
    var currentSpending: Int64 = 0
    var provisionDeposits: Int64 = 0
    var provisionPayments: Int64 = 0
    var savingDeposits: Int64 = 0
    var savingWithdrawals: Int64 = 0
    /// Dépenses liées aux addictions suivies (paris compris).
    var bettingSpending: Int64 = 0
    var plannedBudget: Int64 = 0

    var netSavings: Int64 { savingDeposits - savingWithdrawals }
    /// Consommé sur le budget du mois.
    var consumed: Int64 { currentSpending + provisionDeposits }
    /// Solde budgétaire restant.
    var remainingBudget: Int64 { plannedBudget - consumed }
    /// Reste disponible : revenus − dépenses − provisions − épargne nette.
    var availableCash: Int64 { income - currentSpending - provisionDeposits - netSavings }
    var usageRatio: Double { plannedBudget > 0 ? Double(consumed) / Double(plannedBudget) : 0 }
}

/// Toutes les règles de calcul budgétaire de RISE, au même endroit.
/// Règle clé : un paiement de provision (ex. loyer annuel) n'est jamais compté
/// dans les dépenses du mois, pour éviter de compter deux fois le loyer.
struct BudgetCalculator: Sendable {
    var calendar: Calendar = .rise

    // MARK: Budgets

    /// Budget d'une catégorie pour un mois : la ligne la plus récente dont le mois de début est atteint.
    func budgetAmount(categoryID: UUID, monthKey: String, lines: [BudgetLineValue]) -> Int64 {
        lines
            .filter { $0.categoryID == categoryID && $0.startMonth <= monthKey }
            .max { $0.startMonth < $1.startMonth }?
            .amount ?? 0
    }

    /// Budgets de toutes les catégories pour un mois.
    func categoryBudgets(monthKey: String, lines: [BudgetLineValue]) -> [UUID: Int64] {
        var result: [UUID: Int64] = [:]
        for categoryID in Set(lines.map(\.categoryID)) {
            let amount = budgetAmount(categoryID: categoryID, monthKey: monthKey, lines: lines)
            if amount > 0 { result[categoryID] = amount }
        }
        return result
    }

    /// Budget prévu : budgets de catégories + mensualités des provisions actives.
    func plannedBudget(monthKey: String, lines: [BudgetLineValue], provisions: [ProvisionValue]) -> Int64 {
        let categories = categoryBudgets(monthKey: monthKey, lines: lines).values.reduce(0, +)
        let provisionTotal = provisions
            .filter { !$0.isArchived && $0.startMonth <= monthKey }
            .reduce(0) { $0 + $1.monthlyAmount }
        return categories + provisionTotal
    }

    // MARK: Mois

    func entries(_ entries: [EntryValue], in interval: DateInterval) -> [EntryValue] {
        entries.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    /// Résumé d'un mois (contenant `month`).
    func monthSummary(month: Date, entries all: [EntryValue], lines: [BudgetLineValue], provisions: [ProvisionValue]) -> MonthSummary {
        let interval = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 0)
        var summary = periodSummary(entries(all, in: interval))
        summary.plannedBudget = plannedBudget(monthKey: calendar.monthKey(for: month), lines: lines, provisions: provisions)
        return summary
    }

    /// Totaux d'un ensemble d'opérations, par type.
    func periodSummary(_ entries: [EntryValue]) -> MonthSummary {
        var summary = MonthSummary()
        for entry in entries {
            switch entry.kind {
            case .income: summary.income += entry.amount
            case .expense:
                summary.currentSpending += entry.amount
                if entry.categoryRole?.isAddiction == true { summary.bettingSpending += entry.amount }
            case .provisionDeposit: summary.provisionDeposits += entry.amount
            case .provisionPayment: summary.provisionPayments += entry.amount
            case .savingDeposit: summary.savingDeposits += entry.amount
            case .savingWithdrawal: summary.savingWithdrawals += entry.amount
            }
        }
        return summary
    }

    /// Dépenses courantes par catégorie sur une période.
    /// Dépassement du budget d'une catégorie sur le mois de `date` (0 si pas de budget ou pas de dépassement).
    func overBudget(categoryID: UUID, date: Date, entries: [EntryValue], lines: [BudgetLineValue]) -> Int64 {
        let budget = budgetAmount(categoryID: categoryID, monthKey: calendar.monthKey(for: date), lines: lines)
        guard budget > 0, let interval = calendar.dateInterval(of: .month, for: date) else { return 0 }
        let spent = spendingByCategory(entries, in: interval)[categoryID] ?? 0
        return max(0, spent - budget)
    }

    func spendingByCategory(_ entries: [EntryValue], in interval: DateInterval) -> [UUID: Int64] {
        var result: [UUID: Int64] = [:]
        for entry in self.entries(entries, in: interval) where entry.kind == .expense {
            guard let id = entry.categoryID else { continue }
            result[id, default: 0] += entry.amount
        }
        return result
    }

    // MARK: Provisions, épargne, objectifs

    /// Réserve d'une provision : versements − paiements. Négative = à reconstituer.
    func provisionReserve(provisionID: UUID, entries: [EntryValue], upTo date: Date? = nil) -> Int64 {
        entries.reduce(0) { total, entry in
            guard entry.provisionID == provisionID else { return total }
            if let date, entry.date >= date { return total }
            switch entry.kind {
            case .provisionDeposit: return total + entry.amount
            case .provisionPayment: return total - entry.amount
            default: return total
            }
        }
    }

    /// Vrai si la mensualité de la provision a déjà été versée ce mois-ci.
    func isProvisionDeposited(provisionID: UUID, month: Date, entries: [EntryValue]) -> Bool {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return false }
        return self.entries(entries, in: interval).contains { $0.provisionID == provisionID && $0.kind == .provisionDeposit }
    }

    /// Montant épargné pour un objectif : montant de départ + versements − retraits.
    func goalSaved(goalID: UUID, initialAmount: Int64, entries: [EntryValue]) -> Int64 {
        entries.reduce(initialAmount) { total, entry in
            guard entry.goalID == goalID else { return total }
            switch entry.kind {
            case .savingDeposit: return total + entry.amount
            case .savingWithdrawal: return total - entry.amount
            default: return total
            }
        }
    }

    /// Épargne totale constituée : montants de départ des objectifs + versements − retraits (avant `date` si fournie).
    func totalSavings(entries: [EntryValue], goalsInitialAmount: Int64, before date: Date? = nil) -> Int64 {
        entries.reduce(goalsInitialAmount) { total, entry in
            if let date, entry.date >= date { return total }
            switch entry.kind {
            case .savingDeposit: return total + entry.amount
            case .savingWithdrawal: return total - entry.amount
            default: return total
            }
        }
    }

    /// Versement mensuel nécessaire pour atteindre `target` à `targetDate`.
    func monthlyNeeded(saved: Int64, target: Int64, targetDate: Date?, now: Date = .now) -> Int64? {
        guard let targetDate, target > saved else { return nil }
        let months = calendar.dateComponents([.month], from: calendar.startOfMonth(for: now), to: calendar.startOfMonth(for: targetDate)).month ?? 0
        let count = Int64(max(months, 1))
        return (target - saved + count - 1) / count
    }
}
