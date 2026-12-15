import Foundation
import SwiftData

/// Changement de devise. RISE ne fait aucune conversion de taux de change :
/// les montants gardent les mêmes chiffres (230 000 FCFA devient 230 000 €).
/// Comme les montants sont stockés en plus petite unité (centimes pour l'euro),
/// il faut les remettre à l'échelle quand le nombre de décimales change.
enum CurrencyChangeService {
    /// Remet à l'échelle un montant entre deux devises (arrondi au plus proche).
    static func rescale(_ amount: Int64, from old: Currency, to new: Currency) -> Int64 {
        let oldFactor = old.minorUnitsPerMajor
        let newFactor = new.minorUnitsPerMajor
        if oldFactor == newFactor { return amount }
        if newFactor > oldFactor {
            let ratio = newFactor / oldFactor
            let (result, overflow) = amount.multipliedReportingOverflow(by: ratio)
            return overflow ? Int64.max : result
        }
        let ratio = oldFactor / newFactor
        let half = ratio / 2
        return amount >= 0 ? (amount + half) / ratio : -((-amount + half) / ratio)
    }

    /// Applique le changement de devise à toutes les données et aux réglages.
    @MainActor
    static func change(from old: Currency, to new: Currency, in context: ModelContext, defaults: UserDefaults = .standard) throws {
        defer { defaults.set(new.code, forKey: SettingsKey.currencyCode) }
        guard old.minorUnitsPerMajor != new.minorUnitsPerMajor else { return }
        func r(_ value: Int64) -> Int64 { rescale(value, from: old, to: new) }

        for entry in try context.fetch(FetchDescriptor<LedgerEntry>()) { entry.amount = r(entry.amount) }
        for line in try context.fetch(FetchDescriptor<BudgetLine>()) { line.amount = r(line.amount) }
        for provision in try context.fetch(FetchDescriptor<Provision>()) {
            provision.totalAmount = r(provision.totalAmount)
            provision.monthlyAmount = r(provision.monthlyAmount)
        }
        for goal in try context.fetch(FetchDescriptor<SavingsGoal>()) {
            goal.targetAmount = r(goal.targetAmount)
            goal.initialAmount = r(goal.initialAmount)
        }
        for rule in try context.fetch(FetchDescriptor<AlertRule>()) { rule.amount = r(rule.amount) }
        for decision in try context.fetch(FetchDescriptor<AlertDecision>()) {
            decision.amount = r(decision.amount)
            decision.thresholdAmount = r(decision.thresholdAmount)
        }
        for plan in try context.fetch(FetchDescriptor<RecoveryPlan>()) {
            plan.weeklyLimit = r(plan.weeklyLimit)
            plan.usualBetAmount = r(plan.usualBetAmount)
            plan.spendingAmount = r(plan.spendingAmount)
            plan.estimatedPastSpending = r(plan.estimatedPastSpending)
        }
        for urge in try context.fetch(FetchDescriptor<UrgeLog>()) { urge.avoidedAmount = r(urge.avoidedAmount) }
        let income = Int64(defaults.integer(forKey: SettingsKey.plannedMonthlyIncome))
        defaults.set(Int(r(income)), forKey: SettingsKey.plannedMonthlyIncome)
        try context.save()
    }
}
