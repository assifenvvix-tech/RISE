import Foundation
import SwiftData
import Testing
@testable import RISE

/// Étape 5 : cas limites des calculs, des alertes, des notifications et des données.
@Suite("Montants : cas limites")
struct MoneyEdgeCaseTests {
    @Test("Devises à centimes : saisie, arrondi et affichage")
    func cents() {
        #expect(MoneyFormatter.parse("12,5", currency: .eur) == 1_250)
        #expect(MoneyFormatter.parse("0,01", currency: .eur) == 1)
        #expect(MoneyFormatter.parse("12.50", currency: .usd) == 1_250)
        #expect(MoneyFormatter.parse("12,50", currency: .xof) == 1_250, "Sans centimes, la virgule est ignorée")
        #expect(MoneyFormatter.formatInput("12,345", currency: .eur) == "12,34")
        #expect(MoneyFormatter.number(1_250, currency: .eur) == "12,50")
    }

    @Test("Montant maximal : 12 chiffres, au-delà la saisie est refusée")
    func maximum() {
        #expect(MoneyFormatter.parse("999 999 999 999", currency: .xof) == 999_999_999_999)
        #expect(MoneyFormatter.parse("1 000 000 000 000", currency: .xof) == nil)
        #expect(MoneyFormatter.parse("0001 000", currency: .xof) == 1_000)
        #expect(MoneyFormatter.formatInput("12345678901234567", currency: .xof).filter(\.isNumber).count == 12)
    }

    @Test("Montants nuls ou invalides refusés")
    func invalid() {
        #expect(MoneyFormatter.parse("-500", currency: .xof) == 500, "Le signe moins est ignoré : un montant est toujours positif")
        #expect(MoneyFormatter.parse(",", currency: .eur) == nil)
        #expect(MoneyFormatter.parse("   ", currency: .xof) == nil)
    }

    @Test("Négatifs affichés avec un vrai signe moins")
    func negative() {
        #expect(MoneyFormatter.string(-2_530_000, currency: .xof).hasPrefix("−"))
        #expect(MoneyFormatter.string(Int64.min, currency: .xof).hasPrefix("−"))
    }
}

@Suite("Changement de devise")
@MainActor
struct CurrencyChangeTests {
    @Test("Remise à l'échelle : mêmes chiffres, centimes arrondis")
    func rescale() {
        #expect(CurrencyChangeService.rescale(230_000, from: .xof, to: .eur) == 23_000_000)
        #expect(CurrencyChangeService.rescale(23_000_000, from: .eur, to: .xof) == 230_000)
        #expect(CurrencyChangeService.rescale(1_250, from: .eur, to: .xof) == 13)
        #expect(CurrencyChangeService.rescale(1_249, from: .eur, to: .xof) == 12)
        #expect(CurrencyChangeService.rescale(500, from: .eur, to: .usd) == 500)
        #expect(CurrencyChangeService.rescale(.max, from: .xof, to: .eur) == .max, "Pas de dépassement d'entier")
    }

    @Test("Passer de FCFA à l'euro garde 230 000 affiché partout, budget et reste compris")
    func changeKeepsDisplayedNumbers() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "rise.tests.\(UUID().uuidString)")!
        defaults.set(1_000_000, forKey: SettingsKey.plannedMonthlyIncome)
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        let food = try #require(try context.fetch(FetchDescriptor<BudgetCategory>()).first { $0.name == "Alimentation" })
        let month = Calendar.rise.monthKey(for: .now)
        context.insert(BudgetLine(amount: 240_000, startMonth: month, category: food))
        context.insert(LedgerEntry(amount: 18_500, kind: .expense, category: food))
        context.insert(AlertRule(amount: 50_000))
        context.insert(SavingsGoal(name: "Moto", symbolName: "bicycle", color: .sky, targetAmount: 600_000, initialAmount: 100_000))
        try context.save()

        try CurrencyChangeService.change(from: .xof, to: .eur, in: context, defaults: defaults)

        let entry = try #require(try context.fetch(FetchDescriptor<LedgerEntry>()).first)
        #expect(entry.amount == 1_850_000)
        #expect(try context.fetch(FetchDescriptor<BudgetLine>()).first?.amount == 24_000_000)
        #expect(try context.fetch(FetchDescriptor<AlertRule>()).first?.amount == 5_000_000)
        #expect(try context.fetch(FetchDescriptor<SavingsGoal>()).first?.targetAmount == 60_000_000)
        #expect(defaults.integer(forKey: SettingsKey.plannedMonthlyIncome) == 100_000_000)
        #expect(defaults.string(forKey: SettingsKey.currencyCode) == "EUR")

        try CurrencyChangeService.change(from: .eur, to: .xof, in: context, defaults: defaults)
        #expect(try context.fetch(FetchDescriptor<LedgerEntry>()).first?.amount == 18_500)
        #expect(defaults.integer(forKey: SettingsKey.plannedMonthlyIncome) == 1_000_000)
    }
}

@Suite("Dates et périodes : cas limites")
struct DateEdgeCaseTests {
    let calculator = BudgetCalculator()
    let calendar = Calendar.rise
    let food = UUID()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, _ s: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    @Test("Dépense à 23 h 59 le dernier jour : comptée dans ce mois, pas dans le suivant")
    func monthBoundary() {
        let entries = [
            EntryValue(amount: 1_000, kind: .expense, date: date(2026, 1, 31, 23, 59, 59), categoryID: food),
            EntryValue(amount: 2_000, kind: .expense, date: date(2026, 2, 1, 0, 0, 0), categoryID: food),
        ]
        #expect(calculator.monthSummary(month: date(2026, 1, 15), entries: entries, lines: [], provisions: []).currentSpending == 1_000)
        #expect(calculator.monthSummary(month: date(2026, 2, 15), entries: entries, lines: [], provisions: []).currentSpending == 2_000)
    }

    @Test("Février d'une année bissextile et décembre → janvier")
    func leapYearAndYearEnd() {
        let entries = [
            EntryValue(amount: 500, kind: .expense, date: date(2028, 2, 29), categoryID: food),
            EntryValue(amount: 700, kind: .expense, date: date(2026, 12, 31, 23, 0), categoryID: food),
        ]
        #expect(calculator.monthSummary(month: date(2028, 2, 1), entries: entries, lines: [], provisions: []).currentSpending == 500)
        #expect(calculator.monthSummary(month: date(2027, 1, 1), entries: entries, lines: [], provisions: []).currentSpending == 0)
        #expect(calendar.monthKey(for: date(2026, 12, 31, 23, 0)) == "2026-12")
    }

    @Test("Un budget modifié en mars s'applique à partir de mars, pas avant")
    func budgetChangeApplies() {
        let lines = [
            BudgetLineValue(categoryID: food, amount: 200_000, startMonth: "2026-01"),
            BudgetLineValue(categoryID: food, amount: 240_000, startMonth: "2026-03"),
        ]
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2026-02", lines: lines) == 200_000)
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2026-03", lines: lines) == 240_000)
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2027-01", lines: lines) == 240_000)
        #expect(calculator.budgetAmount(categoryID: food, monthKey: "2025-12", lines: lines) == 0)
    }

    @Test("La semaine commence le lundi : un pari du dimanche compte dans la semaine qui se termine")
    func weekStartsMonday() {
        let stats = RecoveryStatsService()
        let sunday = date(2026, 3, 22)   // dimanche
        let monday = date(2026, 3, 23)   // lundi suivant
        let bets = [BetValue(date: sunday, amount: 1_000), BetValue(date: monday, amount: 2_000)]
        #expect(stats.betsThisWeek(bets, now: date(2026, 3, 22, 20)) == 1_000)
        #expect(stats.betsThisWeek(bets, now: date(2026, 3, 24)) == 2_000)
    }

    @Test("Un pari daté dans le futur ne casse pas la série en cours")
    func futureBet() {
        let stats = RecoveryStatsService()
        let now = date(2026, 3, 18)
        let bets = [BetValue(date: date(2026, 3, 25), amount: 1_000)]
        #expect(stats.daysWithoutBet(bets: bets, start: date(2026, 3, 8), now: now) == 10)
    }

    @Test("Mensualités arrondies au supérieur : l'objectif est toujours atteint à temps")
    func monthlyRoundsUp() {
        let now = date(2026, 1, 10)
        #expect(calculator.monthlyNeeded(saved: 0, target: 100_000, targetDate: date(2026, 4, 1), now: now) == 33_334)
        #expect(calculator.monthlyNeeded(saved: 0, target: 100_000, targetDate: date(2025, 12, 1), now: now) == 100_000, "Échéance dépassée : tout le reste")
        #expect(calculator.monthlyNeeded(saved: 120_000, target: 100_000, targetDate: date(2026, 4, 1), now: now) == nil, "Objectif déjà atteint")
    }

    @Test("Le paiement d'une provision ne compte jamais dans les dépenses ni le budget")
    func provisionPaymentExcluded() {
        let rent = UUID()
        let entries = [
            EntryValue(amount: 230_000, kind: .provisionDeposit, date: date(2026, 3, 1), provisionID: rent),
            EntryValue(amount: 2_760_000, kind: .provisionPayment, date: date(2026, 3, 5), provisionID: rent),
        ]
        let summary = calculator.monthSummary(month: date(2026, 3, 15), entries: entries, lines: [], provisions: [])
        #expect(summary.currentSpending == 0)
        #expect(summary.consumed == 230_000)
        #expect(summary.provisionPayments == 2_760_000)
    }
}

@Suite("Seuils d'alerte : cas limites")
struct AlertEdgeCaseTests {
    func rule(_ amount: Int64, enabled: Bool = true, seconds: Int = 10) -> AlertRuleValue {
        AlertRuleValue(id: UUID(), amount: amount, isEnabled: enabled, appliesToAllCategories: true, categoryIDs: [], reflectionSeconds: seconds, message: "")
    }

    @Test("Exactement au seuil : alerte ; un franc en dessous : rien")
    func exactThreshold() {
        #expect(AlertEvaluator.triggeredRule(amount: 50_000, kind: .expense, categoryID: nil, rules: [rule(50_000)]) != nil)
        #expect(AlertEvaluator.triggeredRule(amount: 49_999, kind: .expense, categoryID: nil, rules: [rule(50_000)]) == nil)
    }

    @Test("Seuil désactivé, revenu, épargne, provision : jamais d'alerte")
    func neverTriggers() {
        #expect(AlertEvaluator.triggeredRule(amount: 90_000, kind: .expense, categoryID: nil, rules: [rule(50_000, enabled: false)]) == nil)
        for kind in [EntryKind.income, .savingDeposit, .savingWithdrawal, .provisionDeposit, .provisionPayment] {
            #expect(AlertEvaluator.triggeredRule(amount: 900_000, kind: kind, categoryID: nil, rules: [rule(50_000)]) == nil)
        }
    }

    @Test("Modification : alerte seulement si le montant augmente et atteint le seuil")
    func editing() {
        #expect(AlertEvaluator.triggeredRule(amount: 60_000, kind: .expense, categoryID: nil, previousAmount: 70_000, rules: [rule(50_000)]) == nil)
        #expect(AlertEvaluator.triggeredRule(amount: 60_000, kind: .expense, categoryID: nil, previousAmount: 60_000, rules: [rule(50_000)]) == nil)
        #expect(AlertEvaluator.triggeredRule(amount: 60_000, kind: .expense, categoryID: nil, previousAmount: 40_000, rules: [rule(50_000)]) != nil)
    }

    @Test("À seuil égal, le moment de réflexion le plus long l'emporte")
    func tieBreak() {
        let short = rule(50_000, seconds: 5), long = rule(50_000, seconds: 30)
        #expect(AlertEvaluator.triggeredRule(amount: 50_000, kind: .expense, categoryID: nil, rules: [short, long])?.id == long.id)
    }

    @Test("Dépassement de budget : rien sans budget, rien pile au budget")
    func overBudgetEdges() {
        let calculator = BudgetCalculator()
        let food = UUID()
        let now = Calendar.rise.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))!
        let lines = [BudgetLineValue(categoryID: food, amount: 100_000, startMonth: "2026-01")]
        let exact = [EntryValue(amount: 100_000, kind: .expense, date: now, categoryID: food)]
        #expect(calculator.overBudget(categoryID: food, date: now, entries: exact, lines: lines) == 0)
        #expect(calculator.overBudget(categoryID: food, date: now, entries: exact, lines: []) == 0)
    }
}

@Suite("Notifications programmées")
struct NotificationPlanTests {
    func defaults() -> UserDefaults {
        let name = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Réglages par défaut : bilan du dimanche, rappel du 1er, 7 encouragements, pas de rappel du soir")
    func defaultsPlan() {
        let planned = NotificationService.plannedNotifications(defaults: defaults())
        let ids = planned.map(\.id)
        #expect(!ids.contains(NotificationService.Identifier.dailyReminder))
        #expect(planned.first { $0.id == NotificationService.Identifier.weeklyReview }?.components == DateComponents(hour: 18, minute: 0, weekday: 1))
        #expect(planned.first { $0.id == NotificationService.Identifier.goalReminder }?.components == DateComponents(day: 1, hour: 9, minute: 0))
        let recovery = planned.filter { $0.id.hasPrefix(NotificationService.Identifier.recoveryPrefix) }
        #expect(recovery.count == 7)
        #expect(Set(recovery.compactMap(\.components.weekday)) == Set(1...7))
        #expect(planned.count < 64, "iOS limite à 64 notifications programmées")
    }

    @Test("Rappel du soir à l'heure choisie, tout désactivable")
    func customPlan() {
        let d = defaults()
        d.set(true, forKey: SettingsKey.dailyReminderEnabled)
        d.set(21 * 60 + 15, forKey: SettingsKey.dailyReminderTime)
        let daily = NotificationService.plannedNotifications(defaults: d).first { $0.id == NotificationService.Identifier.dailyReminder }
        #expect(daily?.components == DateComponents(hour: 21, minute: 15))

        for key in [SettingsKey.dailyReminderEnabled, SettingsKey.weeklyReviewEnabled, SettingsKey.goalRemindersEnabled, SettingsKey.recoveryEncouragementEnabled] {
            d.set(false, forKey: key)
        }
        #expect(NotificationService.plannedNotifications(defaults: d).isEmpty)
    }

    @Test("Heure invalide ramenée dans la journée")
    func invalidTime() {
        let d = defaults()
        d.set(true, forKey: SettingsKey.dailyReminderEnabled)
        d.set(99_999, forKey: SettingsKey.dailyReminderTime)
        let daily = NotificationService.plannedNotifications(defaults: d).first { $0.id == NotificationService.Identifier.dailyReminder }
        #expect(daily?.components == DateComponents(hour: 23, minute: 59))
    }
}

@Suite("Sauvegarde : fichiers altérés")
@MainActor
struct BackupIntegrityTests {
    func backupJSON() throws -> [String: Any] {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        context.insert(LedgerEntry(amount: 18_500, kind: .expense, title: "Marché"))
        try context.save()
        let data = try BackupService.encode(try BackupService.makeBackup(from: context, defaults: UserDefaults(suiteName: "rise.tests.\(UUID().uuidString)")!))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func decode(_ json: [String: Any]) throws -> RiseBackup {
        try BackupService.decode(try JSONSerialization.data(withJSONObject: json))
    }

    @Test("Sauvegarde intacte acceptée")
    func intact() throws {
        #expect(try decode(try backupJSON()).entries.count == 1)
    }

    @Test("Montant négatif, type inconnu ou version future : refusés")
    func tampered() throws {
        var json = try backupJSON()
        var entries = try #require(json["entries"] as? [[String: Any]])
        entries[0]["amount"] = -5
        json["entries"] = entries
        #expect(throws: (any Error).self) { try decode(json) }

        json = try backupJSON()
        entries = try #require(json["entries"] as? [[String: Any]])
        entries[0]["kindRaw"] = "gift"
        json["entries"] = entries
        #expect(throws: (any Error).self) { try decode(json) }

        json = try backupJSON()
        json["version"] = 99
        #expect(throws: (any Error).self) { try decode(json) }
    }

    @Test("Restaurer deux fois ne crée pas de doublons")
    func restoreTwice() throws {
        let backup = try decode(try backupJSON())
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "rise.tests.\(UUID().uuidString)")!
        try BackupService.restore(backup, into: context, defaults: defaults)
        try BackupService.restore(backup, into: context, defaults: defaults)
        #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<BudgetCategory>()) == backup.categories.count)
    }
}
