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
