import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("J'ai envie de dépenser")
struct SpendingAdvisorTests {
    @Test("RISE comprend le montant et l'objet de l'envie", arguments: [
        ("Je veux sortir ce soir, 25 000", "Sortir ce soir", Int64(25_000)),
        ("j'ai envie de parier 5k", "Parier", 5_000),
        ("Nouvelles baskets 45000 FCFA", "Nouvelles baskets", 45_000),
        ("une télé à 2,5 millions", "Une télé", 2_500_000),
        ("restaurant avec 3 amis 18.000 francs", "Restaurant avec 3 amis", 18_000),
    ])
    func parsesSentence(text: String, label: String, amount: Int64) {
        let intent = SpendingIntentParser.parse(text, currency: .xof)
        #expect(intent.amount == amount)
        #expect(intent.label == label)
    }

    @Test("Sans montant dans la phrase, RISE le demandera")
    func missingAmount() {
        let intent = SpendingIntentParser.parse("Je veux m'acheter un téléphone", currency: .xof)
        #expect(intent.amount == nil)
        #expect(intent.label == "M'acheter un téléphone")
    }

    @Test("Montants en euros : les centimes sont gérés")
    func euros() {
        #expect(SpendingIntentParser.parse("cinéma 12,50 €", currency: .eur).amount == 1_250)
    }

    @Test("Les habitudes suivies sont repérées, sans faux positif sur des mots proches")
    func detectsAddiction() {
        #expect(SpendingIntentParser.addiction(in: "parier sur le match 5000") == .sportsBetting)
        #expect(SpendingIntentParser.addiction(in: "deux bières au maquis") == .alcohol)
        #expect(SpendingIntentParser.addiction(in: "un paquet de cigarettes") == .tobacco)
        #expect(SpendingIntentParser.addiction(in: "une chemise pour le travail") == nil)
        #expect(SpendingIntentParser.addiction(in: "vingt litres d'essence") == nil)
    }

    @Test("Impact : reste du mois et jours d'épargne pour le rêve")
    func impact() {
        let calendar = Calendar.rise
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
        let dream = LifeGoalItem(id: UUID(), name: "Ouvrir mon commerce", systemImage: "storefront", saved: 0, target: 3_000_000,
                                 targetDate: calendar.date(from: DateComponents(year: 2029, month: 12, day: 1)), photoData: nil)
        let impact = SpendingImpactCalculator.impact(amount: 25_000, remainingBudget: 100_000, dream: dream, now: now, calendar: calendar)
        #expect(impact.remainingAfter == 75_000)
        #expect(impact.daysLeftInMonth == 12)
        // 3 000 000 sur 36 mois = 83 334 par mois ; 25 000 × 30 / 83 334 ≈ 9 jours.
        #expect(impact.dreamDays == 9)
        let lines = SpendingVoice.impactLines(impact, currency: .xof)
        #expect(lines.count == 2)
        #expect(lines[1].contains("9 jours"))

        let over = SpendingImpactCalculator.impact(amount: 150_000, remainingBudget: 100_000, dream: nil, now: now, calendar: calendar)
        #expect(over.exceedsBudget)
        #expect(SpendingVoice.impactLines(over, currency: .xof).first?.contains("dépasser") == true)
    }

    @Test("Victoires du mois : envies refusées et envies surmontées, ce mois-ci seulement")
    func victories() {
        let now = Date.now
        let lastMonth = Calendar.rise.date(byAdding: .month, value: -1, to: now)!
        let summary = VictoryBoard.summary(
            spending: [(now, 25_000, .renounced), (now, 10_000, .spent), (lastMonth, 50_000, .renounced), (now, 5_000, .waiting)],
            urges: [UrgeValue(date: now, intensity: 3, mood: .calm, outcome: .resisted, avoidedAmount: 5_000, alternative: "")],
            month: now
        )
        #expect(summary == VictorySummary(refusedCount: 2, keptAmount: 30_000))
    }

    @Test("Règle des 24 h : l'envie en attente apparaît sur l'accueil, à trancher une fois le délai passé")
    @MainActor
    func waitingOnHome() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let due = SpendingUrge(label: "Sortie", amount: 25_000)
        due.outcome = .waiting
        due.remindAt = .now.addingTimeInterval(-60)
        let later = SpendingUrge(label: "Baskets", amount: 45_000)
        later.outcome = .waiting
        later.remindAt = .now.addingTimeInterval(3_600)
        context.insert(due)
        context.insert(later)
        try context.save()
        let urges = try context.fetch(FetchDescriptor<SpendingUrge>())
        let home = SnapshotBuilder().home(userName: "", entries: [], budgetLines: [], provisions: [], goals: [], urges: [], plan: nil, spendingUrges: urges)
        #expect(home.waitingUrges.map(\.label) == ["Sortie", "Baskets"])
        #expect(home.waitingUrges.map(\.isDue) == [true, false])
    }

    @Test("Les envies de dépenser sont incluses dans la sauvegarde")
    @MainActor
    func backup() throws {
        let source = try ModelContainerFactory.makeInMemory()
        let urge = SpendingUrge(label: "Sortie", amount: 25_000)
        urge.outcome = .renounced
        urge.addiction = .alcohol
        source.mainContext.insert(urge)
        try source.mainContext.save()
        let data = try BackupService.encode(try BackupService.makeBackup(from: source.mainContext))
        let target = try ModelContainerFactory.makeInMemory()
        try BackupService.restore(try BackupService.decode(data), into: target.mainContext, defaults: UserDefaults(suiteName: "spending-backup-test")!)
        let restored = try #require(try target.mainContext.fetch(FetchDescriptor<SpendingUrge>()).first)
        #expect(restored.label == "Sortie")
        #expect(restored.outcome == .renounced)
        #expect(restored.addiction == .alcohol)
    }
}
