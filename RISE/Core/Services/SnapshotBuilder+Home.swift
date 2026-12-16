import Foundation
import SwiftData

extension SnapshotBuilder {
    /// Date de départ du parcours Recovery : plan, sinon premier pari ou première envie.
    func recoveryStart(plan: RecoveryPlan?, bets: [BetValue], urges: [UrgeValue]) -> Date? {
        if let plan { return plan.startDate }
        return (bets.map(\.date) + urges.map(\.date)).min()
    }

    /// Dépenses d'une addiction (« mises » pour les paris) : celles de la catégorie de la fiche.
    /// Sans fiche, ce sont les dépenses de la catégorie « Paris sportifs » d'origine.
    /// Pour les habitudes sans argent (procrastination, alimentation), ce sont les envies où l'on a craqué.
    func bets(from entries: [LedgerEntry], plan: RecoveryPlan? = nil, urges: [UrgeLog] = []) -> [BetValue] {
        if let plan, !plan.addiction.isFinancial {
            return urges
                .filter { $0.plan?.uuid == plan.uuid && $0.outcome == .bet }
                .map { BetValue(date: $0.date, amount: 0) }
        }
        return entries
            .filter { entry in
                guard entry.kind == .expense, let category = entry.category else { return false }
                if let planCategory = plan?.category { return category.uuid == planCategory.uuid }
                return category.role == .betting
            }
            .map { BetValue(date: $0.date, amount: $0.amount) }
    }

    /// Envies d'une fiche. Les envies sans fiche (anciennes données) vont aux paris sportifs.
    func urges(_ urges: [UrgeLog], for plan: RecoveryPlan?) -> [UrgeLog] {
        guard let plan else { return urges }
        return urges.filter { urge in
            if let owner = urge.plan { return owner.uuid == plan.uuid }
            return plan.addiction == .sportsBetting
        }
    }

    func goalSaved(_ goal: SavingsGoal) -> Int64 {
        calculator.goalSaved(goalID: goal.uuid, initialAmount: goal.initialAmount, entries: (goal.entries ?? []).map(\.value))
    }

    func provisionReserve(_ provision: Provision) -> Int64 {
        calculator.provisionReserve(provisionID: provision.uuid, entries: (provision.entries ?? []).map(\.value))
    }

    func goalItem(_ goal: SavingsGoal) -> GoalItem {
        GoalItem(id: goal.uuid, name: goal.name, systemImage: goal.symbolName, color: goal.color, saved: goalSaved(goal), target: goal.targetAmount, targetDate: goal.targetDate)
    }

    func provisionItem(_ provision: Provision) -> ProvisionItem {
        ProvisionItem(
            id: provision.uuid, name: provision.name, systemImage: provision.symbolName,
            reserve: provisionReserve(provision), totalAmount: provision.totalAmount,
            monthlyAmount: provision.monthlyAmount, dueDate: provision.dueDate
        )
    }

    /// Provisions dont la mensualité du mois n'a pas encore été versée.
    func pendingProvisions(_ provisions: [Provision], now: Date = .now) -> [Provision] {
        let monthKey = calendar.monthKey(for: now)
        return provisions.filter { provision in
            !provision.isArchived && provision.monthlyAmount > 0 && provision.startMonth <= monthKey
                && !calculator.isProvisionDeposited(provisionID: provision.uuid, month: now, entries: (provision.entries ?? []).map(\.value))
        }
    }

    // MARK: Accueil

    func home(
        userName: String,
        now: Date = .now,
        entries: [LedgerEntry],
        budgetLines: [BudgetLine],
        provisions: [Provision],
        goals: [SavingsGoal],
        urges: [UrgeLog],
        plan: RecoveryPlan?,
        spendingUrges: [SpendingUrge] = [],
        payday: Int = 0,
        paydayHandled: String = ""
    ) -> HomeSnapshot {
        let values = entries.map(\.value)
        let activeProvisions = provisions.filter { !$0.isArchived }
        let activeGoals = goals.filter { !$0.isArchived }
        let month = calculator.monthSummary(month: now, entries: values, lines: budgetLines.compactMap(\.value), provisions: activeProvisions.map(\.value))
        let goalsInitial = goals.reduce(0) { $0 + $1.initialAmount }

        let betValues = bets(from: entries, plan: plan, urges: urges)
        let urgeValues = self.urges(urges, for: plan).map(\.value)
        var recovery: RecoverySummary?
        if let start = recoveryStart(plan: plan, bets: betValues, urges: urgeValues) {
            recovery = RecoveryStatsService(calendar: calendar).summary(bets: betValues, urges: urgeValues, start: start, now: now)
            recovery?.addiction = plan?.addiction ?? .sportsBetting
            recovery?.name = plan?.displayName ?? AddictionKind.sportsBetting.label
        }

        let lifeGoal = activeGoals.first(where: \.isLifeGoal).map { goal in
            LifeGoalItem(id: goal.uuid, name: goal.name, systemImage: goal.symbolName, saved: goalSaved(goal),
                         target: goal.targetAmount, targetDate: goal.targetDate, photoData: goal.photoData)
        }

        var snapshot = HomeSnapshot(
            userName: userName,
            period: AnalysisPeriod(.month, containing: now),
            plannedBudget: month.plannedBudget,
            currentSpending: month.currentSpending,
            provisionDeposits: month.provisionDeposits,
            income: month.income,
            savingsTotal: calculator.totalSavings(entries: values, goalsInitialAmount: goalsInitial),
            savingsThisMonth: month.netSavings,
            provisionsTotal: activeProvisions.reduce(0) { $0 + provisionReserve($1) },
            pendingProvisions: pendingProvisions(activeProvisions, now: now).map {
                PendingProvisionItem(id: $0.uuid, name: $0.name, amount: $0.monthlyAmount)
            },
            goals: activeGoals
                .sorted { $0.createdAt < $1.createdAt }
                .map { goal in
                    GoalProgressItem(id: goal.uuid, name: goal.name, systemImage: goal.symbolName, saved: goalSaved(goal), target: goal.targetAmount, targetDate: goal.targetDate)
                },
            recovery: recovery,
            recentEntries: entries
                .filter { $0.kind != .provisionDeposit }
                .sorted { $0.date > $1.date }
                .prefix(5)
                .map(entryItem),
            lifeGoal: lifeGoal,
            victories: VictoryBoard.summary(
                spending: spendingUrges.map { (date: $0.date, amount: $0.amount, outcome: $0.outcome) },
                urges: urges.map(\.value), month: now, calendar: calendar
            ),
            waitingUrges: spendingUrges
                .filter { $0.outcome == .waiting }
                .sorted { ($0.remindAt ?? $0.date) < ($1.remindAt ?? $1.date) }
                .map { urge in
                    let remindAt = urge.remindAt ?? urge.date
                    return WaitingUrgeItem(id: urge.uuid, label: urge.label, amount: urge.amount, remindAt: remindAt, isDue: remindAt <= now)
                }
        )
        let knownCategories = Dictionary(
            (entries.compactMap(\.category) + budgetLines.compactMap(\.category)).map { ($0.uuid, (name: $0.name, color: $0.color)) },
            uniquingKeysWith: { first, _ in first }
        )
        (snapshot.spendingShares, snapshot.sharesArePlanned) = spendingShares(
            entries: values, budgetLines: budgetLines.compactMap(\.value), categories: knownCategories, provisionDeposits: month.provisionDeposits,
            remaining: month.plannedBudget - month.currentSpending - month.provisionDeposits, now: now
        )
        snapshot.payday = paydayItem(day: payday, handled: paydayHandled, lifeGoal: lifeGoal, entries: values, now: now)
        return snapshot
    }

    /// Parts de la jauge des dépenses : dépenses du mois par catégorie, réserves, puis « Il reste ».
    /// Sans aucune dépense encore, la jauge montre les budgets prévus par catégorie.
    func spendingShares(entries: [EntryValue], budgetLines: [BudgetLineValue], categories: [UUID: (name: String, color: CategoryColorToken)],
                        provisionDeposits: Int64, remaining: Int64, now: Date = .now) -> ([CategoryShare], Bool) {
        guard let interval = calendar.dateInterval(of: .month, for: now) else { return ([], false) }
        let spent = calculator.spendingByCategory(entries, in: interval)
        var shares: [CategoryShare] = []
        var planned = false
        if spent.isEmpty {
            planned = true
            let budgets = calculator.categoryBudgets(monthKey: calendar.monthKey(for: now), lines: budgetLines)
            for (id, amount) in budgets {
                guard let category = categories[id] else { continue }
                shares.append(CategoryShare(id: id, name: category.name, color: category.color, amount: amount))
            }
        } else {
            var others: Int64 = 0
            for (id, amount) in spent {
                if let category = categories[id] {
                    shares.append(CategoryShare(id: id, name: category.name, color: category.color, amount: amount))
                } else {
                    others += amount
                }
            }
            if others > 0 { shares.append(CategoryShare(id: Self.othersID, name: "Autres dépenses", color: .slate, amount: others)) }
            if provisionDeposits > 0 { shares.append(CategoryShare(id: Self.reservesID, name: "Mis de côté (réserves)", color: .gold, amount: provisionDeposits)) }
            if remaining > 0 { shares.append(CategoryShare(id: Self.remainingID, name: "Il reste", color: .emerald, amount: remaining)) }
        }
        return (shares.sorted { $0.amount > $1.amount }, planned)
    }

    static let othersID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let reservesID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!
    static let remainingID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A3")!

    /// Carte du jour de paie : du jour de paie aux deux jours suivants, tant que la personne
    /// ne l'a pas traitée et n'a rien versé pour son rêve depuis.
    func paydayItem(day: Int, handled: String, lifeGoal: LifeGoalItem?, entries: [EntryValue], now: Date = .now) -> PaydayItem? {
        guard let start = Payday.currentWindowStart(day: day, now: now, calendar: calendar),
              Payday.key(for: start, calendar: calendar) != handled else { return nil }
        if let lifeGoal, entries.contains(where: { $0.kind == .savingDeposit && $0.goalID == lifeGoal.id && $0.date >= start }) {
            return nil
        }
        return PaydayItem(date: start, suggestedAmount: lifeGoal?.monthlyNeeded(from: now, calendar: calendar), dreamName: lifeGoal?.name)
    }

    // MARK: Objectifs

    func goals(goals: [SavingsGoal], provisions: [Provision]) -> GoalsSnapshot {
        GoalsSnapshot(
            goals: goals.filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }.map(goalItem),
            provisions: provisions.filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }.map(provisionItem)
        )
    }
}

/// Actions sur les provisions, partagées entre l'Accueil et l'onglet Objectifs.
enum ProvisionActions {
    /// Enregistre le versement mensuel d'une provision.
    static func deposit(_ provision: Provision, amount: Int64? = nil, date: Date = .now, in context: ModelContext) {
        context.insert(LedgerEntry(amount: amount ?? provision.monthlyAmount, kind: .provisionDeposit, date: date, title: provision.name, provision: provision))
    }

    /// Enregistre le paiement de la dépense provisionnée (ex. loyer annuel).
    /// Pour une provision annuelle, l'échéance passe à l'année suivante.
    static func pay(_ provision: Provision, amount: Int64, date: Date = .now, in context: ModelContext, calendar: Calendar = .rise) {
        context.insert(LedgerEntry(amount: amount, kind: .provisionPayment, date: date, title: provision.name, provision: provision))
        if provision.recurrence == .yearly, let due = provision.dueDate {
            provision.dueDate = calendar.date(byAdding: .year, value: 1, to: due)
        }
    }

    /// Verse automatiquement la mensualité des provisions en mode automatique (au lancement).
    static func applyAutomaticDeposits(in context: ModelContext, now: Date = .now) throws {
        let provisions = try context.fetch(FetchDescriptor<Provision>(predicate: #Predicate { $0.autoDeposit && !$0.isArchived }))
        let pending = SnapshotBuilder().pendingProvisions(provisions, now: now)
        guard !pending.isEmpty else { return }
        for provision in pending {
            deposit(provision, date: now, in: context)
        }
        try context.save()
    }
}
