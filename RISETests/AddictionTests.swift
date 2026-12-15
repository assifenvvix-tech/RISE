import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("Questionnaire rapide : estimations")
struct AddictionEstimatorTests {
    @Test("10 000 par semaine pendant 1 à 3 ans")
    func weekly() {
        #expect(AddictionEstimator.yearlyCost(amount: 10_000, period: .week) == 520_000)
        #expect(AddictionEstimator.monthlyCost(amount: 10_000, period: .week) == 43_334)
        #expect(AddictionEstimator.weeklyCost(amount: 10_000, period: .week) == 10_000)
        #expect(AddictionEstimator.pastSpending(amount: 10_000, period: .week, duration: .oneToThreeYears) == 1_040_000)
        #expect(AddictionEstimator.suggestedWeeklyLimit(amount: 10_000, period: .week) == 5_000)
    }

    @Test("2 000 par jour")
    func daily() {
        #expect(AddictionEstimator.yearlyCost(amount: 2_000, period: .day) == 730_000)
        #expect(AddictionEstimator.monthlyCost(amount: 2_000, period: .day) == 60_834)
        #expect(AddictionEstimator.weeklyCost(amount: 2_000, period: .day) == 14_000)
        #expect(AddictionEstimator.pastSpending(amount: 2_000, period: .day, duration: .overFiveYears) == 4_380_000)
    }

    @Test("« Par jour » ne compte que les jours où l'on dépense, et aucun arrondi ne s'accumule")
    func perDayFollowsFrequency() {
        // Cas signalé : 25 000 par jour, plusieurs fois par semaine, depuis plus de 5 ans.
        #expect(AddictionEstimator.yearlyCost(amount: 25_000, period: .day, frequency: .severalPerWeek) == 4_550_000)
        #expect(AddictionEstimator.pastSpending(amount: 25_000, period: .day, duration: .overFiveYears, frequency: .severalPerWeek) == 27_300_000)
        #expect(AddictionEstimator.pastSpending(amount: 25_000, period: .day, duration: .overFiveYears, frequency: .daily) == 54_750_000)
        #expect(AddictionEstimator.amountPerOccasion(amount: 25_000, period: .day, frequency: .severalPerWeek) == 25_000)
        // « Par semaine » avec « moins souvent » : 24 occasions par an, pas 52.
        #expect(AddictionEstimator.yearlyCost(amount: 10_000, period: .week, frequency: .lessOften) == 240_000)
    }

    @Test("Montant par occasion selon la fréquence")
    func perOccasion() {
        // 10 000 par semaine, environ 3,5 fois par semaine : environ 2 858 par fois.
        #expect(AddictionEstimator.amountPerOccasion(amount: 10_000, period: .week, frequency: .severalPerWeek) == 2_858)
        #expect(AddictionEstimator.amountPerOccasion(amount: 10_000, period: .week, frequency: .weekly) == 10_000)
        #expect(AddictionEstimator.amountPerOccasion(amount: 2_000, period: .day, frequency: .daily) == 2_000)
    }

    @Test("Montants énormes : pas de dépassement d'entier")
    func overflow() {
        #expect(AddictionEstimator.pastSpending(amount: .max / 2, period: .day, duration: .overFiveYears) == .max)
        #expect(AddictionEstimator.monthlyCost(amount: 0, period: .week) == 0)
    }

    @Test("Réponses complètes seulement avec les 4 questions (et un nom pour « Autre »)")
    func completeness() {
        var answers = AddictionAnswers(addiction: .alcohol)
        #expect(!answers.isComplete)
        answers.frequency = .weekly
        answers.duration = .underSixMonths
        answers.amount = 5_000
        #expect(!answers.isComplete)
        answers.mode = .reduce
        #expect(answers.isComplete)
        #expect(answers.monthlySavingsGoal == answers.monthlyCost / 2)
        #expect(answers.weeklyLimit == 2_500)

        var other = AddictionAnswers(addiction: .other, frequency: .daily, duration: .underSixMonths, amount: 500, mode: .stop)
        #expect(!other.isComplete)
        other.customName = "Cola"
        #expect(other.isComplete)
    }
}

@Suite("Recovery multi-addictions")
@MainActor
struct MultiAddictionTests {
    let builder = SnapshotBuilder()

    func answers(_ kind: AddictionKind, amount: Int64 = 10_000) -> AddictionAnswers {
        AddictionAnswers(addiction: kind, frequency: .severalPerWeek, duration: .oneToThreeYears, amount: amount, period: .week, mode: .stop)
    }

    @Test("Chaque addiction a sa catégorie ; les paris reprennent la catégorie d'origine")
    func categories() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let betting = try RecoveryActions.createPlan(answers(.sportsBetting), in: context)
        let alcohol = try RecoveryActions.createPlan(answers(.alcohol), in: context)
        #expect(betting.category?.role == .betting)
        #expect(betting.category?.name == "Paris sportifs")
        #expect(alcohol.category?.role == .addiction)
        #expect(alcohol.category?.name == "Alcool")
        #expect(alcohol.estimatedPastSpending == 1_040_000)
        #expect(alcohol.usualBetAmount == 2_858)
        // Catégories initiales créées avant, sans doublon.
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        #expect(categories.filter { $0.role == .betting }.count == 1)
        #expect(categories.count == 17)
    }

    @Test("Les dépenses et envies d'une addiction ne se mélangent pas avec celles d'une autre")
    func separation() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let calendar = Calendar.rise
        let now = Date.now
        let betting = try RecoveryActions.createPlan(answers(.sportsBetting), startDate: calendar.date(byAdding: .day, value: -20, to: now)!, in: context)
        let alcohol = try RecoveryActions.createPlan(answers(.alcohol), startDate: calendar.date(byAdding: .day, value: -20, to: now)!, in: context)
        context.insert(LedgerEntry(amount: 3_000, kind: .expense, date: calendar.date(byAdding: .day, value: -2, to: now)!, category: alcohol.category))
        let urge = UrgeLog(intensity: 3, mood: .bored, pauseCompleted: true, outcome: .resisted, avoidedAmount: 1_000)
        context.insert(urge)
        urge.plan = betting
        try context.save()

        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let urges = try context.fetch(FetchDescriptor<UrgeLog>())
        let bettingSnapshot = builder.recovery(entries: entries, urges: urges, plan: betting)
        let alcoholSnapshot = builder.recovery(entries: entries, urges: urges, plan: alcohol)

        #expect(bettingSnapshot.summary.daysWithoutBet == 20)
        #expect(bettingSnapshot.urgesTotal == 1)
        #expect(alcoholSnapshot.summary.daysWithoutBet == 2)
        #expect(alcoholSnapshot.urgesTotal == 0)
        #expect(alcoholSnapshot.addiction == .alcohol)
        #expect(alcoholSnapshot.pastSpending == 1_040_000)

        // Les deux comptent dans les dépenses liées aux addictions.
        let summary = builder.calculator.periodSummary(entries.map(\.value))
        #expect(summary.bettingSpending == 3_000)
    }

    @Test("Anciennes données : une fiche Paris sportifs est créée une seule fois et récupère les envies")
    func legacyMigration() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "rise.tests.\(UUID().uuidString)")!
        try SeedDataService.seedCategoriesIfNeeded(in: context)
        let betting = try #require(try context.fetch(FetchDescriptor<BudgetCategory>()).first { $0.role == .betting })
        context.insert(LedgerEntry(amount: 2_000, kind: .expense, category: betting))
        context.insert(UrgeLog(intensity: 2, mood: .calm, pauseCompleted: true, outcome: .resisted, avoidedAmount: 0))
        try context.save()

        try RecoveryActions.normalize(in: context, defaults: defaults)
        let plans = try context.fetch(FetchDescriptor<RecoveryPlan>())
        #expect(plans.count == 1)
        #expect(plans.first?.addiction == .sportsBetting)
        #expect(plans.first?.category?.uuid == betting.uuid)
        #expect(try context.fetch(FetchDescriptor<UrgeLog>()).first?.plan?.uuid == plans.first?.uuid)

        // Fiche supprimée par l'utilisateur : elle ne revient pas.
        context.delete(try #require(plans.first))
        try context.save()
        try RecoveryActions.normalize(in: context, defaults: defaults)
        #expect(try context.fetchCount(FetchDescriptor<RecoveryPlan>()) == 0)
    }

    @Test("Sauvegarde : les fiches et leurs envies sont restaurées avec leur addiction")
    func backup() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "rise.tests.\(UUID().uuidString)")!
        let alcohol = try RecoveryActions.createPlan(answers(.alcohol), in: context)
        let urge = UrgeLog(intensity: 3, mood: .stressed, pauseCompleted: true, outcome: .resisted, avoidedAmount: 2_000)
        context.insert(urge)
        urge.plan = alcohol
        try context.save()

        let backup = try BackupService.decode(try BackupService.encode(try BackupService.makeBackup(from: context, defaults: defaults)))
        let targetContainer = try ModelContainerFactory.makeInMemory()
        let target = targetContainer.mainContext
        try BackupService.restore(backup, into: target, defaults: defaults)

        let restored = try #require(try target.fetch(FetchDescriptor<RecoveryPlan>()).first)
        #expect(restored.addiction == .alcohol)
        #expect(restored.estimatedPastSpending == alcohol.estimatedPastSpending)
        #expect(restored.category?.name == "Alcool")
        #expect(restored.urges?.count == 1)
    }
}

@Suite("Coach")
struct CoachTests {
    func context(_ kind: AddictionKind, mode: RecoveryMode = .stop, frequency: UsageFrequency? = .daily) -> CoachContext {
        CoachContext(
            addiction: kind, name: kind.label, mode: mode, frequency: frequency, monthlyCost: 60_000, pastSpending: 1_000_000,
            daysWithout: 5, longestStreak: 12, nextMilestone: 7, urgesTotal: 4, urgesOvercome: 3, avoidedAmount: 9_000,
            weeklyLimit: nil, spentThisWeek: 0, riskiestSlot: VulnerabilitySlot(weekday: 6, dayPart: .evening, count: 3),
            frequentMood: .stressed, goalName: "Moto", goalRemaining: 300_000
        )
    }

    @Test("Alcool quotidien et objectif « arrêter » : conseil de sécurité en premier")
    func safetyFirst() {
        let tips = CoachService().tips(for: context(.alcohol), currency: .xof)
        #expect(tips.first?.kind == .safety)
        #expect(CoachService().tips(for: context(.sportsBetting), currency: .xof).contains { $0.kind == .safety } == false)
    }

    @Test("Argent : ce que l'objectif permet de garder et le délai pour l'objectif d'épargne")
    func moneyTip() throws {
        let tip = try #require(CoachService().tips(for: context(.tobacco), currency: .xof).first { $0.kind == .money })
        #expect(tip.message.contains("5 mois"), "300 000 ÷ 60 000 = 5 mois")
        let reduce = try #require(CoachService().tips(for: context(.tobacco, mode: .reduce), currency: .xof).first { $0.kind == .money })
        #expect(reduce.message.contains("10 mois"), "En réduisant de moitié : 300 000 ÷ 30 000")
    }

    @Test("Moment à risque, émotion et astuce propre à l'addiction")
    func personalTips() {
        let tips = CoachService().tips(for: context(.shopping), currency: .xof)
        #expect(tips.contains { $0.kind == .risk && $0.message.contains("vendredi") })
        #expect(tips.contains { $0.kind == .mood })
        #expect(tips.contains { $0.kind == .habit && $0.message.contains("48 heures") })
    }

    @Test("Les consignes du coach conversationnel contiennent la situation et les limites")
    func prompt() {
        let text = CoachPrompt.instructions(context: context(.alcohol), currency: .xof)
        #expect(text.contains("Alcool"))
        #expect(text.contains("ne pose aucun diagnostic"))
        #expect(text.contains("urgences"))
        #expect(text.contains("60"))
    }
}

@Suite("Questionnaire rapide : ce qui manque")
struct MissingAnswersTests {
    @Test("Le bouton grisé dit quelle question reste sans réponse")
    func missing() {
        var answers = AddictionAnswers(addiction: .sportsBetting, frequency: .severalPerWeek, duration: .overFiveYears, amount: 25_000, period: .day)
        #expect(answers.missingAnswers == ["ton objectif (question 4)"])
        answers.mode = .stop
        #expect(answers.missingAnswers.isEmpty)
        #expect(answers.isComplete)
        #expect(AddictionAnswers(addiction: .alcohol).missingAnswers.count == 4)
    }
}
