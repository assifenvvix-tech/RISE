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

extension RecoveryActions {
    /// Réévalue, une fois par semaine, le niveau de dépendance de chaque habitude suivie.
    /// Renvoie vrai si au moins un niveau a été recalculé.
    @MainActor
    @discardableResult
    static func reassessLevels(in context: ModelContext, now: Date = .now) throws -> Bool {
        let plans = try context.fetch(FetchDescriptor<RecoveryPlan>())
        guard plans.contains(where: { DependencyAssessor.isDue(lastAssessed: $0.levelAssessedAt, now: now) }) else { return false }
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let urges = try context.fetch(FetchDescriptor<UrgeLog>())
        let builder = SnapshotBuilder()
        for plan in plans where DependencyAssessor.isDue(lastAssessed: plan.levelAssessedAt, now: now) {
            let snapshot = builder.recovery(entries: entries, urges: urges, plan: plan, now: now)
            let level = builder.dependencyLevel(plan: plan, entries: entries, urges: urges, daysWithout: snapshot.summary.daysWithoutBet, now: now)
            plan.previousLevelRaw = plan.levelRaw
            plan.level = level
            plan.levelAssessedAt = now
        }
        try context.save()
        return true
    }
}

// MARK: - Coffre « Mettre à l'abri » (simulé : RISE ne détient aucun argent)

/// Résumé du coffre.
struct VaultSummary: Equatable, Sendable {
    var locked: Int64
    var available: Int64
    var nextUnlock: Date?
    var count: Int

    static let empty = VaultSummary(locked: 0, available: 0, nextUnlock: nil, count: 0)
}

@MainActor
enum VaultActions {
    /// Met une somme à l'abri : RISE l'enregistre comme versement d'épargne (elle sort du « reste à vivre »)
    /// et la marque verrouillée jusqu'à la date choisie.
    @discardableResult
    static func putAside(amount: Int64, lock: VaultLock, dreamDate: Date?, source: VaultSource, note: String = "",
                         in context: ModelContext, now: Date = .now) -> VaultDeposit {
        let unlock = lock.unlockDate(from: now, dreamDate: dreamDate)
        let title = "Coffre : à l'abri jusqu'au \(unlock.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "fr_FR"))))"
        let entry = LedgerEntry(amount: amount, kind: .savingDeposit, date: now, title: title)
        context.insert(entry)
        let deposit = VaultDeposit(amount: amount, lock: lock, unlockDate: unlock, source: source, note: note, date: now)
        deposit.entryID = entry.uuid
        context.insert(deposit)
        try? context.save()
        return deposit
    }

    /// Récupère une somme du coffre (retrait d'épargne).
    static func withdraw(_ deposit: VaultDeposit, in context: ModelContext, now: Date = .now) {
        guard deposit.withdrawnAt == nil else { return }
        context.insert(LedgerEntry(amount: deposit.amount, kind: .savingWithdrawal, date: now, title: "Coffre : somme récupérée"))
        deposit.withdrawnAt = now
        try? context.save()
    }

    nonisolated static func summary(_ deposits: [VaultDeposit], now: Date = .now) -> VaultSummary {
        let active = deposits.filter { $0.withdrawnAt == nil }
        let locked = active.filter { $0.unlockDate > now }
        return VaultSummary(
            locked: locked.reduce(Int64(0)) { $0 + $1.amount },
            available: active.filter { $0.unlockDate <= now }.reduce(Int64(0)) { $0 + $1.amount },
            nextUnlock: locked.map(\.unlockDate).min(),
            count: active.count
        )
    }
}

// MARK: - « Faire grandir » (simulation pédagogique, aucun placement réel)

/// Profils proposés : volontairement prudents. Pas de profil « dynamique » : il ressemblerait trop à un pari.
enum GrowthProfile: String, CaseIterable, Identifiable, Sendable {
    case prudent, balanced

    var id: Self { self }

    var label: String {
        switch self {
        case .prudent: "Prudent"
        case .balanced: "Équilibré"
        }
    }

    var detail: String {
        switch self {
        case .prudent: "Surtout des obligations et de l'épargne sûre, un peu d'actions. Ça monte lentement, ça baisse peu."
        case .balanced: "Moitié actions, moitié obligations, très diversifié. Ça peut baisser certaines années : il faut tenir dans la durée."
        }
    }

    /// Hypothèses annuelles (bas, central, haut), en pourcentage. Ce sont des hypothèses, pas des promesses.
    var yearlyRates: (low: Double, mid: Double, high: Double) {
        switch self {
        case .prudent: return (low: 0.01, mid: 0.03, high: 0.05)
        case .balanced: return (low: -0.01, mid: 0.05, high: 0.08)
        }
    }
}

/// Projection d'une simulation.
struct GrowthProjection: Equatable, Sendable {
    var invested: Int64
    var low: Int64
    var mid: Int64
    var high: Int64
}

enum GrowthSimulator {
    static let minimumYears = 1
    static let maximumYears = 20

    /// Projection d'un versement de départ et d'un versement mensuel, avec intérêts composés mensuels.
    static func project(initial: Int64, monthly: Int64, years: Int, profile: GrowthProfile) -> GrowthProjection {
        let months = max(min(years, maximumYears), minimumYears) * 12
        func value(_ yearly: Double) -> Int64 {
            let rate = pow(1 + yearly, 1.0 / 12.0) - 1
            var total = Double(initial)
            for _ in 0..<months { total = total * (1 + rate) + Double(monthly) }
            return Int64(total.rounded())
        }
        let rates = profile.yearlyRates
        return GrowthProjection(invested: initial + monthly * Int64(months), low: value(rates.low), mid: value(rates.mid), high: value(rates.high))
    }
}

/// Accès à « Faire grandir » : pour les jeux d'argent et les paris, seulement après plusieurs mois de stabilité,
/// et jamais tant qu'une dépendance est forte.
enum GrowthGate {
    static let requiredStableDays = 90

    enum Status: Equatable, Sendable {
        case open
        case locked(reason: String, daysLeft: Int?)
    }

    struct Habit: Equatable, Sendable {
        var addiction: AddictionKind
        var daysWithout: Int
        var level: DependencyLevel?
    }

    static func status(habits: [Habit]) -> Status {
        if habits.contains(where: { $0.level == .severe }) {
            return .locked(reason: "Ta dépendance est encore forte. On stabilise d'abord : le coffre « Mettre à l'abri » protège ton argent sans risque.", daysLeft: nil)
        }
        let gamblers = habits.filter { $0.addiction == .sportsBetting || $0.addiction == .gambling }
        if let shortest = gamblers.map(\.daysWithout).min(), shortest < requiredStableDays {
            return .locked(reason: "La Bourse monte et descend : pour quelqu'un qui sort des paris, ça peut réveiller l'envie de jouer. RISE l'ouvre après \(requiredStableDays) jours sans jeu.", daysLeft: requiredStableDays - shortest)
        }
        return .open
    }
}
