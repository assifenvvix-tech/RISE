import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("Calculs budgétaires")
struct BudgetCalculatorTests {
    let calculator = BudgetCalculator()
    let calendar = Calendar.rise

    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    let food = UUID(), fuel = UUID(), betting = UUID(), rent = UUID(), goal = UUID()

    var exampleLines: [BudgetLineValue] {
        [240_000, 35_000, 1_667, 15_000, 120_000, 20_000, 100_000].map {
            BudgetLineValue(categoryID: UUID(), amount: $0, startMonth: "2026-01")
        }
    }

    var rentProvision: ProvisionValue {
        ProvisionValue(id: rent, monthlyAmount: 230_000, startMonth: "2026-01", isArchived: false)
    }

    @Test("Budget d'exemple : 761 667 prévus, 238 333 de reste prévisionnel")
    func exampleBudget() {
        let planned = calculator.plannedBudget(monthKey: "2026-03", lines: exampleLines, provisions: [rentProvision])
        #expect(planned == 761_667)
        #expect(1_000_000 - planned == 238_333)
    }

    @Test("Le loyer annuel payé n'est jamais compté deux fois")
    func rentNotDoubleCounted() {
        let entries = [
            EntryValue(amount: 1_000_000, kind: .income, date: date(2026, 1, 1)),
            EntryValue(amount: 2_760_000, kind: .provisionPayment, date: date(2026, 1, 2), provisionID: rent),
            EntryValue(amount: 230_000, kind: .provisionDeposit, date: date(2026, 1, 3), provisionID: rent),
            EntryValue(amount: 50_000, kind: .expense, date: date(2026, 1, 4), categoryID: food, categoryRole: .standard),
        ]
        let summary = calculator.monthSummary(month: date(2026, 1, 15), entries: entries, lines: exampleLines, provisions: [rentProvision])
        #expect(summary.currentSpending == 50_000)
        #expect(summary.provisionDeposits == 230_000)
        #expect(summary.consumed == 280_000)
        #expect(summary.remainingBudget == 761_667 - 280_000)
        #expect(summary.availableCash == 1_000_000 - 50_000 - 230_000)
    }

    @Test("Loyer payé en début de période : réserve négative puis reconstituée en 12 mois")
    func rentReserveRebuilds() {
        var entries = [EntryValue(amount: 2_760_000, kind: .provisionPayment, date: date(2026, 1, 2), provisionID: rent)]
        #expect(calculator.provisionReserve(provisionID: rent, entries: entries) == -2_760_000)
        for month in 1...12 {
            entries.append(EntryValue(amount: 230_000, kind: .provisionDeposit, date: date(2026, month, 5), provisionID: rent))
        }
        #expect(calculator.provisionReserve(provisionID: rent, entries: entries) == 0)
        #expect(calculator.isProvisionDeposited(provisionID: rent, month: date(2026, 6, 20), entries: entries))
    }

    @Test("Un nouveau budget s'applique à partir de son mois, l'ancien reste valable avant")
    func budgetLineVersioning() {
        let lines = [
            BudgetLineValue(categoryID: food, amount: 240_000, startMonth: "2026-01"),
            BudgetLineValue(categoryID: food, amount: 200_000, startMonth: "2026-06"),
        ]
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2026-05", lines: lines) == 240_000)
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2026-06", lines: lines) == 200_000)
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2025-12", lines: lines) == 0)
    }

    @Test("Les mises de paris sont des dépenses courantes et sont isolées pour Recovery")
    func bettingSpending() {
        let entries = [
            EntryValue(amount: 5_000, kind: .expense, date: date(2026, 2, 1), categoryID: betting, categoryRole: .betting),
            EntryValue(amount: 30_000, kind: .expense, date: date(2026, 2, 2), categoryID: fuel, categoryRole: .standard),
        ]
        let summary = calculator.periodSummary(entries)
        #expect(summary.currentSpending == 35_000)
        #expect(summary.bettingSpending == 5_000)
    }

    @Test("Épargne : montant de départ + versements − retraits")
    func savings() {
        let entries = [
            EntryValue(amount: 50_000, kind: .savingDeposit, date: date(2026, 1, 1), goalID: goal),
            EntryValue(amount: 10_000, kind: .savingWithdrawal, date: date(2026, 2, 1), goalID: goal),
            EntryValue(amount: 20_000, kind: .savingDeposit, date: date(2026, 2, 1)),
        ]
        #expect(calculator.goalSaved(goalID: goal, initialAmount: 100_000, entries: entries) == 140_000)
        #expect(calculator.totalSavings(entries: entries, goalsInitialAmount: 100_000) == 160_000)
    }

    @Test("Effort mensuel pour atteindre un objectif")
    func monthlyNeeded() {
        let needed = calculator.monthlyNeeded(saved: 450_000, target: 1_500_000, targetDate: date(2026, 11, 1), now: date(2026, 1, 10))
        #expect(needed == 105_000)
        #expect(calculator.monthlyNeeded(saved: 2, target: 1, targetDate: date(2026, 11, 1)) == nil)
    }
}

@Suite("Stockage SwiftData")
@MainActor
struct StorageTests {
    @Test("Catégories initiales créées une seule fois, avec les rôles Paris et Épargne")
    func seedsCategories() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        #expect(try SeedDataService.seedCategoriesIfNeeded(in: context))
        #expect(try SeedDataService.seedCategoriesIfNeeded(in: context) == false)
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        #expect(categories.count == 16)
        #expect(categories.filter { $0.role == .betting }.count == 1)
        #expect(categories.filter { $0.role == .savings }.count == 1)
    }

    @Test("Budget d'exemple appliqué : 761 667 FCFA prévus")
    func appliesExampleBudget() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.applyExampleBudget(in: context, currency: .xof)
        let lines = try context.fetch(FetchDescriptor<BudgetLine>()).compactMap(\.value)
        let provisions = try context.fetch(FetchDescriptor<Provision>()).map(\.value)
        let planned = BudgetCalculator().plannedBudget(monthKey: Calendar.rise.monthKey(for: .now), lines: lines, provisions: provisions)
        #expect(planned == 761_667)
    }

    @Test("Une opération enregistrée garde sa catégorie et son type")
    func savesEntry() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        let food = try #require(try context.fetch(FetchDescriptor<BudgetCategory>()).first { $0.name == "Alimentation" })
        context.insert(LedgerEntry(amount: 18_500, kind: .expense, title: "Marché", category: food))
        try context.save()
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(entries.count == 1)
        #expect(entries.first?.value.categoryID == food.uuid)
        #expect(food.entries?.count == 1)
    }
}

@Suite("Parcours Recovery")
struct RecoveryStatsTests {
    let stats = RecoveryStatsService()
    let calendar = Calendar.rise

    func day(_ offset: Int, from now: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: now)!
    }

    @Test("Jours sans pari comptés depuis le dernier pari")
    func daysWithout() {
        let now = Date.now
        let bets = [BetValue(date: day(-30, from: now), amount: 5_000), BetValue(date: day(-12, from: now), amount: 5_000)]
        #expect(stats.daysWithoutBet(bets: bets, start: day(-60, from: now), now: now) == 12)
        #expect(stats.daysWithoutBet(bets: [], start: day(-5, from: now), now: now) == 5)
    }

    @Test("Une rechute remet le compteur à zéro sans effacer la plus longue série")
    func relapseKeepsBestStreak() {
        let now = Date.now
        let start = day(-40, from: now)
        let bets = [BetValue(date: day(-10, from: now), amount: 2_000), BetValue(date: now, amount: 1_000)]
        #expect(stats.daysWithoutBet(bets: bets, start: start, now: now) == 0)
        #expect(stats.longestStreak(bets: bets, start: start, now: now) == 30)
    }

    @Test("Envies surmontées et argent gardé")
    func urges() {
        let now = Date.now
        let urges = [
            UrgeValue(date: now, intensity: 4, mood: .stressed, outcome: .resisted, avoidedAmount: 10_000, alternative: ""),
            UrgeValue(date: now, intensity: 2, mood: .bored, outcome: .resisted, avoidedAmount: 5_000, alternative: ""),
            UrgeValue(date: now, intensity: 5, mood: .sad, outcome: .bet, avoidedAmount: 0, alternative: ""),
        ]
        let summary = stats.summary(bets: [], urges: urges, start: day(-3, from: now), now: now)
        #expect(summary.urgesOvercome == 2)
        #expect(summary.avoidedAmount == 15_000)
    }
}

@Suite("Analyses")
@MainActor
struct AnalyticsTests {
    @Test("Répartition et budget prévu/réel calculés depuis les vraies opérations")
    func analyticsFromEntries() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.applyExampleBudget(in: context, currency: .xof)
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        let food = try #require(categories.first { $0.name == "Alimentation" })
        let betting = try #require(categories.first { $0.role == .betting })
        context.insert(LedgerEntry(amount: 40_000, kind: .expense, category: food))
        context.insert(LedgerEntry(amount: 5_000, kind: .expense, category: betting))
        try context.save()

        let snapshot = SnapshotBuilder().analytics(
            period: AnalysisPeriod(.month),
            entries: try context.fetch(FetchDescriptor<LedgerEntry>()),
            categories: categories,
            budgetLines: try context.fetch(FetchDescriptor<BudgetLine>()),
            goals: []
        )
        #expect(snapshot.totalSpending == 45_000)
        #expect(snapshot.budgetComparisons.first { $0.name == "Alimentation" }?.planned == 240_000)
        #expect(snapshot.budgetComparisons.first { $0.name == "Alimentation" }?.actual == 40_000)
        #expect(snapshot.betting.last?.value == 5_000)
    }
}
