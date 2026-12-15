import Foundation
import SwiftData
import Testing
@testable import RISE

/// Parcours complets à travers plusieurs modules, sur une vraie base SwiftData en mémoire.
/// Chaque test vérifie qu'une action dans un onglet se répercute correctement dans les autres.
@Suite("Modules reliés")
@MainActor
struct IntegrationTests {
    let calendar = Calendar.rise
    let builder = SnapshotBuilder()
    /// Date fixe au milieu du mois, pour des calculs stables.
    let now = Calendar.rise.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 12))!

    func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now)! }

    /// Base prête : catégories, budget d'exemple (761 667 prévus) et loyer en provision.
    func makeContext() throws -> (ModelContainer, ModelContext) {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.applyExampleBudget(in: context, currency: .xof, now: now)
        return (container, context)
    }

    func category(_ name: String, in context: ModelContext) throws -> BudgetCategory {
        try #require(try context.fetch(FetchDescriptor<BudgetCategory>()).first { $0.name == name })
    }

    func home(_ context: ModelContext) throws -> HomeSnapshot {
        builder.home(
            userName: "", now: now,
            entries: try context.fetch(FetchDescriptor<LedgerEntry>()),
            budgetLines: try context.fetch(FetchDescriptor<BudgetLine>()),
            provisions: try context.fetch(FetchDescriptor<Provision>()),
            goals: try context.fetch(FetchDescriptor<SavingsGoal>()),
            urges: try context.fetch(FetchDescriptor<UrgeLog>()),
            plan: try context.fetch(FetchDescriptor<RecoveryPlan>()).first
        )
    }

    @Test("Une dépense apparaît dans l'historique, le budget de sa catégorie, l'accueil et les analyses")
    func expenseFlowsEverywhere() throws {
        let (container, context) = try makeContext()
        _ = container
        let food = try category("Alimentation", in: context)
        context.insert(LedgerEntry(amount: 18_500, kind: .expense, date: daysAgo(1), title: "Marché", category: food))
        try context.save()

        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        let lines = try context.fetch(FetchDescriptor<BudgetLine>())

        let expenses = builder.expenses(period: AnalysisPeriod(.month, containing: now), entries: entries, categories: categories, budgetLines: lines, budgetMonth: now)
        #expect(expenses.entries.map(\.title) == ["Marché"])
        #expect(expenses.totalExpenses == 18_500)
        let foodRow = try #require(expenses.budgets.first { $0.id == food.uuid })
        #expect(foodRow.spent == 18_500)
        #expect(foodRow.budget == 240_000)

        let homeSnapshot = try home(context)
        #expect(homeSnapshot.plannedBudget == 761_667)
        #expect(homeSnapshot.consumed == 18_500)
        #expect(homeSnapshot.remaining == 761_667 - 18_500)

        let analytics = builder.analytics(period: AnalysisPeriod(.month, containing: now), entries: entries, categories: categories, budgetLines: lines, goals: [], now: now)
        #expect(analytics.totalSpending == 18_500)
        #expect(analytics.budgetComparisons.first { $0.id == food.uuid }?.actual == 18_500)
    }

    @Test("Un pari compte dans les dépenses et remet la série Recovery à zéro, sans effacer les progrès")
    func betFlowsToRecovery() throws {
        let (container, context) = try makeContext()
        _ = container
        let betting = try #require(try context.fetch(FetchDescriptor<BudgetCategory>()).first { $0.role == .betting })
        context.insert(RecoveryPlan(startDate: daysAgo(10), mode: .stop))
        context.insert(UrgeLog(date: daysAgo(3), intensity: 8, mood: .bored, pauseCompleted: true, outcome: .resisted, avoidedAmount: 5_000))
        try context.save()

        #expect(try home(context).recovery?.daysWithoutBet == 10)

        context.insert(LedgerEntry(amount: 2_000, kind: .expense, date: now, title: "Pari", category: betting))
        try context.save()

        let homeSnapshot = try home(context)
        #expect(homeSnapshot.recovery?.daysWithoutBet == 0)
        #expect(homeSnapshot.recovery?.urgesOvercome == 1)
        #expect(homeSnapshot.recovery?.avoidedAmount == 5_000)
        #expect(homeSnapshot.recovery?.betSpendingThisMonth == 2_000)
        #expect(homeSnapshot.consumed == 2_000)

        let recovery = builder.recovery(
            entries: try context.fetch(FetchDescriptor<LedgerEntry>()),
            urges: try context.fetch(FetchDescriptor<UrgeLog>()),
            plan: try context.fetch(FetchDescriptor<RecoveryPlan>()).first,
            now: now
        )
        #expect(recovery.longestStreak == 10)
        #expect(recovery.summary.daysWithoutBet == 0)

        let analytics = builder.analytics(
            period: AnalysisPeriod(.month, containing: now),
            entries: try context.fetch(FetchDescriptor<LedgerEntry>()),
            categories: try context.fetch(FetchDescriptor<BudgetCategory>()),
            budgetLines: try context.fetch(FetchDescriptor<BudgetLine>()),
            goals: [], now: now
        )
        #expect(analytics.betting.reduce(0) { $0 + $1.value } == 2_000)
    }

    @Test("Loyer : la provision compte dans le budget, le paiement annuel ne compte jamais deux fois")
    func rentIsNeverCountedTwice() throws {
        let (container, context) = try makeContext()
        _ = container
        let rent = try #require(try context.fetch(FetchDescriptor<Provision>()).first)
        let dueBefore = try #require(rent.dueDate)
        #expect(try home(context).pendingProvisions.count == 1)

        ProvisionActions.deposit(rent, date: now, in: context)
        ProvisionActions.pay(rent, amount: 2_760_000, date: now, in: context)
        try context.save()

        let homeSnapshot = try home(context)
        #expect(homeSnapshot.pendingProvisions.isEmpty)
        #expect(homeSnapshot.provisionDeposits == 230_000)
        #expect(homeSnapshot.currentSpending == 0)
        #expect(homeSnapshot.consumed == 230_000)
        #expect(homeSnapshot.provisionsTotal == 230_000 - 2_760_000)
        #expect(rent.dueDate == calendar.date(byAdding: .year, value: 1, to: dueBefore))
    }

    @Test("Épargne vers un objectif : progression, accueil et reste disponible, sans toucher au budget")
    func savingTransfer() throws {
        let (container, context) = try makeContext()
        _ = container
        let goal = SavingsGoal(name: "Moto", symbolName: "bicycle", color: .sky, targetAmount: 600_000, initialAmount: 100_000)
        context.insert(goal)
        let salary = try category("Salaire", in: context)
        context.insert(LedgerEntry(amount: 1_000_000, kind: .income, date: daysAgo(15), category: salary))
        context.insert(LedgerEntry(amount: 50_000, kind: .savingDeposit, date: daysAgo(2), goal: goal))
        context.insert(LedgerEntry(amount: 10_000, kind: .savingWithdrawal, date: daysAgo(1), goal: goal))
        try context.save()

        let homeSnapshot = try home(context)
        #expect(homeSnapshot.goals.first?.saved == 140_000)
        #expect(homeSnapshot.savingsTotal == 140_000)
        #expect(homeSnapshot.savingsThisMonth == 40_000)
        #expect(homeSnapshot.consumed == 0)

        let summary = builder.calculator.monthSummary(
            month: now,
            entries: try context.fetch(FetchDescriptor<LedgerEntry>()).map(\.value),
            lines: [], provisions: []
        )
        #expect(summary.availableCash == 1_000_000 - 40_000)

        let goals = builder.goals(goals: [goal], provisions: [])
        #expect(goals.goals.first?.saved == 140_000)
    }

    @Test("Une catégorie archivée disparaît des budgets mais ses dépenses restent dans les totaux")
    func archivedCategoryKeepsHistory() throws {
        let (container, context) = try makeContext()
        _ = container
        let fuel = try category("Transport et carburant", in: context)
        context.insert(LedgerEntry(amount: 25_000, kind: .expense, date: daysAgo(1), category: fuel))
        fuel.isArchived = true
        try context.save()

        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let expenses = builder.expenses(
            period: AnalysisPeriod(.month, containing: now), entries: entries,
            categories: try context.fetch(FetchDescriptor<BudgetCategory>()),
            budgetLines: try context.fetch(FetchDescriptor<BudgetLine>()), budgetMonth: now
        )
        #expect(expenses.budgets.contains { $0.id == fuel.uuid } == false)
        #expect(expenses.totalExpenses == 25_000)
        #expect(expenses.entries.first?.categoryName == "Transport et carburant")
    }

    @Test("Seuil d'alerte limité à une catégorie : déclenché seulement pour elle")
    func alertRuleScopedToCategory() throws {
        let (container, context) = try makeContext()
        _ = container
        let food = try category("Alimentation", in: context)
        let fuel = try category("Transport et carburant", in: context)
        context.insert(AlertRule(amount: 20_000, appliesToAllCategories: false, categories: [fuel]))
        try context.save()
        let rules = try context.fetch(FetchDescriptor<AlertRule>()).map(\.value)

        #expect(AlertEvaluator.triggeredRule(amount: 30_000, kind: .expense, categoryID: fuel.uuid, rules: rules) != nil)
        #expect(AlertEvaluator.triggeredRule(amount: 30_000, kind: .expense, categoryID: food.uuid, rules: rules) == nil)
    }
}

@Suite("Effet d'un pari sur Recovery")
struct BetImpactTests {
    let stats = RecoveryStatsService()
    let calendar = Calendar.rise
    let now = Calendar.rise.date(from: DateComponents(year: 2026, month: 3, day: 18, hour: 12))!

    func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now)! }

    @Test("Pari aujourd'hui : la série de 6 jours repart à zéro")
    func resetsStreak() {
        let impact = stats.betImpact(amount: 2_000, date: now, bets: [BetValue(date: daysAgo(6), amount: 1_000)], start: daysAgo(30), weeklyLimit: nil, now: now)
        #expect(impact.streakBefore == 6)
        #expect(impact.streakAfter == 0)
        #expect(impact.resetsStreak)
        #expect(impact.weeklyLimit == nil)
    }

    @Test("Pari ancien saisi en retard : la série actuelle n'est pas touchée")
    func oldBetKeepsStreak() {
        let impact = stats.betImpact(amount: 2_000, date: daysAgo(20), bets: [BetValue(date: daysAgo(6), amount: 1_000)], start: daysAgo(30), weeklyLimit: nil, now: now)
        #expect(impact.resetsStreak == false)
    }

    @Test("Plan « réduire » : dépassement de la limite de la semaine signalé")
    func weeklyLimit() {
        // 18 mars 2026 est un mercredi : le lundi 16 est dans la même semaine.
        let monday = calendar.date(from: DateComponents(year: 2026, month: 3, day: 16, hour: 10))!
        let impact = stats.betImpact(amount: 3_000, date: now, bets: [BetValue(date: monday, amount: 3_000)], start: daysAgo(30), weeklyLimit: 5_000, now: now)
        #expect(impact.weekSpentBefore == 3_000)
        #expect(impact.weekSpentAfter == 6_000)
        #expect(impact.exceedsLimit)
    }

    @Test("Aucun parcours commencé : pas de série à perdre")
    func noJourneyYet() {
        let impact = stats.betImpact(amount: 1_000, date: now, bets: [], start: nil, weeklyLimit: nil, now: now)
        #expect(impact.resetsStreak == false)
    }
}

@Suite("Navigation entre modules")
@MainActor
struct RoutingTests {
    @Test("Chaque notification ouvre le bon écran")
    func notificationRoutes() {
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.dailyReminder) == .addEntry)
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.weeklyReview) == .budgets)
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.goalReminder) == .goals)
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.recoveryPrefix + "3") == .recovery)
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.budgetPrefix + "abc.2026-03") == .budgets)
        #expect(AppRoute(notificationIdentifier: "autre") == nil)
    }

    @Test("Ouvrir les budgets depuis l'accueil : onglet Argent et action en attente consommée une seule fois")
    func routerConsumesOnce() {
        let router = AppRouter()
        router.open(.budgets)
        #expect(router.selectedTab == .money)
        #expect(router.consume(.addEntry) == false)
        #expect(router.consume(.budgets))
        #expect(router.consume(.budgets) == false)
        router.open(.goals)
        #expect(router.selectedTab == .money)
        #expect(router.pending == .goals)
        router.open(.recovery)
        #expect(router.selectedTab == .recovery)
        #expect(router.pending == nil)
    }

    @Test("Trois onglets seulement : Accueil, Argent, Recovery")
    func threeTabs() {
        #expect(AppTab.allCases.map(\.title) == ["Accueil", "Argent", "Recovery"])
        for route in [AppRoute.expenses, .budgets, .addEntry, .goals, .analytics] {
            #expect(route.tab == .money)
        }
    }
}
