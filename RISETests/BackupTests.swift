import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("Sauvegarde et restauration")
@MainActor
struct BackupTests {
    private func makeDefaults() -> UserDefaults {
        let name = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // Le conteneur doit rester en vie pendant tout le test : un contexte sans conteneur fait planter SwiftData.
    @Test("Export puis import dans une base vide : mêmes données, mêmes liens")
    func roundTrip() throws {
        let sourceContainer = try ModelContainerFactory.makeInMemory()
        let source = sourceContainer.mainContext
        let sourceDefaults = makeDefaults()
        sourceDefaults.set("Awa", forKey: SettingsKey.userName)
        sourceDefaults.set(true, forKey: SettingsKey.biometricLockEnabled)
        sourceDefaults.set(1_000_000, forKey: SettingsKey.plannedMonthlyIncome)

        try SeedDataService.applyExampleBudget(in: source, currency: .xof)
        let food = try #require(try source.fetch(FetchDescriptor<BudgetCategory>()).first { $0.name == "Alimentation" })
        let goal = SavingsGoal(name: "Moto", symbolName: "bicycle", color: .sky, targetAmount: 600_000)
        goal.isLifeGoal = true
        goal.photoData = Data([9, 8, 7])
        source.insert(goal)
        sourceDefaults.set(AssistantTone.direct.rawValue, forKey: SettingsKey.assistantTone)
        source.insert(LedgerEntry(amount: 18_500, kind: .expense, title: "Marché", category: food))
        source.insert(LedgerEntry(amount: 25_000, kind: .savingDeposit, goal: goal))
        source.insert(AlertRule(amount: 50_000))
        source.insert(RecoveryPlan(mode: .stop))
        source.insert(UrgeLog(intensity: 7, mood: .stressed, pauseCompleted: true, outcome: .resisted, avoidedAmount: 5_000))
        try source.save()

        let data = try BackupService.encode(try BackupService.makeBackup(from: source, defaults: sourceDefaults))
        let backup = try BackupService.decode(data)

        let targetContainer = try ModelContainerFactory.makeInMemory()
        let target = targetContainer.mainContext
        let targetDefaults = makeDefaults()
        try BackupService.restore(backup, into: target, defaults: targetDefaults)

        #expect(try target.fetchCount(FetchDescriptor<BudgetCategory>()) == source.fetchCount(FetchDescriptor<BudgetCategory>()))
        #expect(try target.fetchCount(FetchDescriptor<LedgerEntry>()) == 2)
        #expect(try target.fetchCount(FetchDescriptor<BudgetLine>()) == source.fetchCount(FetchDescriptor<BudgetLine>()))
        #expect(try target.fetchCount(FetchDescriptor<Provision>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<AlertRule>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<RecoveryPlan>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<UrgeLog>()) == 1)

        let restoredGoal = try #require(try target.fetch(FetchDescriptor<SavingsGoal>()).first)
        #expect(restoredGoal.entries?.first?.amount == 25_000)
        #expect(restoredGoal.isLifeGoal)
        #expect(restoredGoal.photoData == Data([9, 8, 7]))
        #expect(targetDefaults.string(forKey: SettingsKey.assistantTone) == AssistantTone.direct.rawValue)
        let restoredFood = try #require(try target.fetch(FetchDescriptor<BudgetCategory>()).first { $0.name == "Alimentation" })
        #expect(restoredFood.entries?.first?.amount == 18_500)

        #expect(targetDefaults.string(forKey: SettingsKey.userName) == "Awa")
        #expect(targetDefaults.bool(forKey: SettingsKey.biometricLockEnabled))
        #expect(targetDefaults.integer(forKey: SettingsKey.plannedMonthlyIncome) == 1_000_000)

        // Le même calcul donne le même résultat avant et après restauration.
        let month = Calendar.rise.monthKey(for: .now)
        let calculator = BudgetCalculator()
        let before = calculator.plannedBudget(monthKey: month, lines: try source.fetch(FetchDescriptor<BudgetLine>()).compactMap(\.value), provisions: try source.fetch(FetchDescriptor<Provision>()).map(\.value))
        let after = calculator.plannedBudget(monthKey: month, lines: try target.fetch(FetchDescriptor<BudgetLine>()).compactMap(\.value), provisions: try target.fetch(FetchDescriptor<Provision>()).map(\.value))
        #expect(before == after)
    }

    @Test("Un fichier qui n'est pas une sauvegarde RISE est refusé")
    func rejectsGarbage() {
        #expect(throws: (any Error).self) { try BackupService.decode(Data("pas une sauvegarde".utf8)) }
    }

    @Test("Export CSV : en-tête et une ligne par opération")
    func csv() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        context.insert(LedgerEntry(amount: 18_500, kind: .expense, title: "Marché"))
        try context.save()
        let text = String(decoding: try BackupService.makeCSV(from: context, currency: .xof), as: UTF8.self)
        let lines = text.split(whereSeparator: \.isNewline)
        #expect(lines.count == 2)
        #expect(text.contains("Marché"))
    }
}

@Suite("Dépassement de budget")
struct OverBudgetTests {
    @Test("Dépassement calculé sur le mois de la dépense uniquement")
    func overBudget() {
        let calculator = BudgetCalculator()
        let calendar = Calendar.rise
        let food = UUID()
        let march = calendar.date(from: DateComponents(year: 2026, month: 3, day: 20, hour: 12))!
        let february = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 12))!
        let lines = [BudgetLineValue(categoryID: food, amount: 100_000, startMonth: "2026-01")]
        let entries = [
            EntryValue(amount: 80_000, kind: .expense, date: march, categoryID: food),
            EntryValue(amount: 30_000, kind: .expense, date: march, categoryID: food),
            EntryValue(amount: 90_000, kind: .expense, date: february, categoryID: food),
        ]
        #expect(calculator.overBudget(categoryID: food, date: march, entries: entries, lines: lines) == 10_000)
        #expect(calculator.overBudget(categoryID: food, date: february, entries: entries, lines: lines) == 0)
        #expect(calculator.overBudget(categoryID: UUID(), date: march, entries: entries, lines: lines) == 0)
    }
}
