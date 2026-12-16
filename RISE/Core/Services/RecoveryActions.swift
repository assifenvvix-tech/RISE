import Foundation
import SwiftData

/// Réponses du questionnaire rapide pour une addiction.
struct AddictionAnswers: Equatable {
    var addiction: AddictionKind
    var customName: String = ""
    var frequency: UsageFrequency?
    var duration: UsageDuration?
    var amount: Int64 = 0
    var period: SpendingPeriod = .week
    var mode: RecoveryMode?
    /// Habitudes sans argent : le moment à risque remplace le montant, et un objectif personnel s'ajoute.
    var moment: DayPart?
    var goalTitle: String = ""
    var goalPhotoData: Data?

    var isComplete: Bool {
        frequency != nil && duration != nil && (addiction.isFinancial ? amount > 0 : moment != nil) && mode != nil
            && (addiction != .other || !customName.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    /// Questions encore sans réponse, dans l'ordre, pour dire clairement ce qui manque.
    var missingAnswers: [String] {
        var missing: [String] = []
        if addiction == .other && customName.trimmingCharacters(in: .whitespaces).isEmpty { missing.append("le nom de l'habitude") }
        if frequency == nil { missing.append("la fréquence (question 1)") }
        if duration == nil { missing.append("la durée (question 2)") }
        if addiction.isFinancial && amount <= 0 { missing.append("le montant (question 3)") }
        if !addiction.isFinancial && moment == nil { missing.append("le moment (question 3)") }
        if mode == nil { missing.append("ton objectif (question 4)") }
        return missing
    }

    var monthlyCost: Int64 { AddictionEstimator.monthlyCost(amount: amount, period: period, frequency: frequency) }
    var yearlyCost: Int64 { AddictionEstimator.yearlyCost(amount: amount, period: period, frequency: frequency) }
    var pastSpending: Int64 {
        guard let duration else { return 0 }
        return AddictionEstimator.pastSpending(amount: amount, period: period, duration: duration, frequency: frequency)
    }
    var weeklyLimit: Int64 { mode == .reduce ? AddictionEstimator.suggestedWeeklyLimit(amount: amount, period: period, frequency: frequency) : 0 }
    /// Ce que l'objectif permet de garder chaque mois : tout en arrêtant, la moitié en réduisant.
    var monthlySavingsGoal: Int64 { mode == .reduce ? monthlyCost / 2 : monthlyCost }
    var amountPerOccasion: Int64 {
        guard let frequency else { return 0 }
        return AddictionEstimator.amountPerOccasion(amount: amount, period: period, frequency: frequency)
    }
}

/// Création et entretien des fiches Recovery.
enum RecoveryActions {
    /// Catégorie de dépenses d'une addiction : la catégorie « Paris sportifs » d'origine pour les paris,
    /// sinon une catégorie dédiée, créée au besoin.
    @MainActor
    static func category(for addiction: AddictionKind, customName: String = "", in context: ModelContext) throws -> BudgetCategory {
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        if addiction == .sportsBetting, let betting = categories.first(where: { $0.role == .betting }) {
            betting.isArchived = false
            return betting
        }
        let name = addiction == .other && !customName.isEmpty ? customName : addiction.categoryName
        if let existing = categories.first(where: { $0.role == .addiction && $0.name == name }) {
            existing.isArchived = false
            return existing
        }
        let category = BudgetCategory(
            name: name, symbolName: addiction.symbol, color: addiction.color,
            kind: .expense, role: addiction == .sportsBetting ? .betting : .addiction,
            sortOrder: (categories.map(\.sortOrder).max() ?? 0) + 1
        )
        context.insert(category)
        return category
    }

    /// Crée la fiche Recovery d'une addiction à partir du questionnaire.
    @MainActor
    @discardableResult
    static func createPlan(_ answers: AddictionAnswers, startDate: Date = .now, in context: ModelContext) throws -> RecoveryPlan {
        // Les catégories initiales doivent exister avant d'y rattacher l'addiction.
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        let plan = RecoveryPlan(
            startDate: startDate, mode: answers.mode ?? .stop, weeklyLimit: answers.weeklyLimit,
            usualBetAmount: answers.amountPerOccasion, addiction: answers.addiction
        )
        plan.customName = answers.customName.trimmingCharacters(in: .whitespaces)
        plan.frequency = answers.frequency
        plan.duration = answers.duration
        plan.spendingAmount = answers.amount
        plan.spendingPeriod = answers.period
        plan.estimatedPastSpending = answers.addiction.isFinancial ? answers.pastSpending : 0
        plan.riskMoment = answers.moment
        plan.goalTitle = answers.goalTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.goalPhotoData = answers.goalPhotoData
        // Pas de catégorie de dépenses pour la procrastination ou l'alimentation : on y suit des envies, pas de l'argent.
        plan.category = answers.addiction.isFinancial ? try category(for: answers.addiction, customName: plan.customName, in: context) : nil
        context.insert(plan)
        try context.save()
        return plan
    }

    /// Met à niveau les données créées avant le suivi multi-addictions :
    /// - une fiche « Paris sportifs » est créée si des paris ou des envies existent sans fiche ;
    /// - chaque fiche est reliée à sa catégorie ;
    /// - les anciennes envies sont rattachées à la fiche des paris.
    @MainActor
    static func normalize(in context: ModelContext, defaults: UserDefaults = .standard) throws {
        let migratedKey = "recoveryMultiAddictionMigrated"
        var plans = try context.fetch(FetchDescriptor<RecoveryPlan>(sortBy: [SortDescriptor(\.startDate)]))
        let orphanUrges = try context.fetch(FetchDescriptor<UrgeLog>()).filter { $0.plan == nil }
        let bettingEntries = try context.fetch(FetchDescriptor<LedgerEntry>()).filter { $0.kind == .expense && $0.category?.role == .betting }

        // Une seule fois : ensuite, une fiche supprimée par l'utilisateur ne doit pas réapparaître.
        if !defaults.bool(forKey: migratedKey) && plans.isEmpty && (!orphanUrges.isEmpty || !bettingEntries.isEmpty) {
            let start = (orphanUrges.map(\.date) + bettingEntries.map(\.date)).min() ?? .now
            let plan = RecoveryPlan(startDate: start, mode: .stop, addiction: .sportsBetting)
            context.insert(plan)
            plans.insert(plan, at: 0)
        }
        for plan in plans where plan.category == nil && plan.addiction.isFinancial {
            plan.category = try category(for: plan.addiction, customName: plan.customName, in: context)
        }
        if let target = plans.first(where: { $0.addiction == .sportsBetting }) {
            for urge in orphanUrges { urge.plan = target }
        }
        defaults.set(true, forKey: migratedKey)
        if context.hasChanges { try context.save() }
    }
}
