import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("Version simplifiée 1.2")
struct SimplificationTests {
    @Test("Saisie rapide : les catégories les plus utilisées passent en premier, sinon l'ordre des réglages")
    func categoriesByUsage() {
        let items = [(name: "Alimentation", order: 0, uses: 2), (name: "Transport", order: 1, uses: 9), (name: "Santé", order: 2, uses: 0), (name: "Loisirs", order: 3, uses: 2)]
        let ordered = CategoryOrdering.byUsage(items, count: { $0.uses }, sortOrder: { $0.order }).map(\.name)
        #expect(ordered == ["Transport", "Alimentation", "Loisirs", "Santé"])
        let fresh = CategoryOrdering.byUsage(items, count: { _ in 0 }, sortOrder: { $0.order }).map(\.name)
        #expect(fresh == ["Alimentation", "Transport", "Santé", "Loisirs"])
    }

    @Test("L'accueil montre les 5 dernières opérations, sans les versements automatiques de réserve")
    @MainActor
    func homeRecentEntries() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let now = Date.now
        for day in 0..<7 {
            context.insert(LedgerEntry(amount: Int64(1_000 * (day + 1)), kind: .expense, date: now.addingTimeInterval(TimeInterval(-86_400 * day)), title: "Dépense \(day)"))
        }
        context.insert(LedgerEntry(amount: 50_000, kind: .provisionDeposit, date: now, title: "Loyer"))
        try context.save()
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let home = SnapshotBuilder().home(userName: "", entries: entries, budgetLines: [], provisions: [], goals: [], urges: [], plan: nil)
        #expect(home.recentEntries.map(\.title) == ["Dépense 0", "Dépense 1", "Dépense 2", "Dépense 3", "Dépense 4"])
    }
}

@Suite("Accueil de départ simplifié")
struct OnboardingDefaultsTests {
    @Test("Seuil d'alerte par défaut : 50 000 FCFA, rien pour les autres monnaies")
    func defaultAlertAmount() {
        #expect(SeedDataService.defaultAlertAmount(for: .xof) == 50_000)
        #expect(SeedDataService.defaultAlertAmount(for: .xaf) == 50_000)
        #expect(SeedDataService.defaultAlertAmount(for: .eur) == nil)
    }

    @Test("Le seuil par défaut n'est créé qu'une fois, et jamais s'il existe déjà un seuil")
    @MainActor
    func defaultAlertRuleOnce() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.addDefaultAlertRuleIfNeeded(in: context, currency: .xof)
        try SeedDataService.addDefaultAlertRuleIfNeeded(in: context, currency: .xof)
        try context.save()
        let rules = try context.fetch(FetchDescriptor<AlertRule>())
        #expect(rules.map(\.amount) == [50_000])
    }
}

@Suite("Assistant RISE : plan de vie")
struct LifePlanTests {
    @Test("Effort mensuel arrondi au supérieur, nul si le rêve est déjà financé")
    func monthlyTarget() {
        #expect(LifePlan.monthlyTarget(cost: 3_000_000, months: 36) == 83_334)
        #expect(LifePlan.monthlyTarget(cost: 1_200_000, months: 12) == 100_000)
        #expect(LifePlan.monthlyTarget(cost: 1_000_000, saved: 1_000_000, months: 12) == 0)
        #expect(LifePlan.monthlyTarget(cost: 1_000_000, months: 0) == 0)
    }

    @Test("Le plan donne la part du revenu et prévient si l'effort est trop lourd")
    func planText() {
        let doable = AssistantVoice.plan(dream: "Ouvrir mon commerce", cost: 3_000_000, horizon: .threeYears, income: 500_000, tone: .gentle, currency: .xof)
        #expect(doable.contains("83"))
        #expect(doable.contains("17 %"))
        #expect(doable.contains("faisable"))
        let heavy = AssistantVoice.plan(dream: "Maison", cost: 12_000_000, horizon: .oneYear, income: 500_000, tone: .direct, currency: .xof)
        #expect(heavy.contains("200 %"))
        #expect(heavy.contains("couper des dépenses"))
        let noIncome = AssistantVoice.plan(dream: "Voyage", cost: 600_000, horizon: .oneYear, income: 0, tone: .gentle, currency: .xof)
        #expect(!noIncome.contains("%"))
    }

    @Test("Un seul rêve à la fois, visible sur l'accueil avec sa photo")
    @MainActor
    func singleLifeGoal() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try LifeGoalActions.setLifeGoal(name: "Voyager", cost: 600_000, targetDate: nil, photoData: nil, in: context)
        try LifeGoalActions.setLifeGoal(name: "Ouvrir mon commerce", cost: 3_000_000, targetDate: DreamHorizon.threeYears.targetDate(), photoData: Data([1, 2, 3]), in: context)
        try context.save()
        let goals = try context.fetch(FetchDescriptor<SavingsGoal>())
        #expect(goals.count == 2)
        #expect(goals.filter(\.isLifeGoal).map(\.name) == ["Ouvrir mon commerce"])
        let home = SnapshotBuilder().home(userName: "", entries: [], budgetLines: [], provisions: [], goals: goals, urges: [], plan: nil)
        #expect(home.lifeGoal?.name == "Ouvrir mon commerce")
        #expect(home.lifeGoal?.photoData == Data([1, 2, 3]))
        #expect(home.lifeGoal?.systemImage == "storefront")
    }

    @Test("Le ton change la phrase de RISE sur l'accueil")
    func homeLineTone() {
        #expect(AssistantVoice.homeLine(progress: 0.6, tone: .gentle) != AssistantVoice.homeLine(progress: 0.6, tone: .direct))
        #expect(AssistantVoice.homeLine(progress: 1, tone: .gentle).contains("bravo"))
    }
}
