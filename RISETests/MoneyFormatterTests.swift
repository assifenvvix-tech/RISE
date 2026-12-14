import Foundation
import Testing
@testable import RISE

@Suite("Mise en forme des montants")
struct MoneyFormatterTests {
    @Test("FCFA sans décimales, milliers séparés")
    func formatsFCFA() {
        let text = MoneyFormatter.string(230_000, currency: .xof)
        #expect(text.hasSuffix("FCFA"))
        let digits = text.filter(\.isNumber)
        #expect(digits == "230000")
        #expect(!text.contains(","))
    }

    @Test("Montant négatif signalé")
    func formatsNegative() {
        let text = MoneyFormatter.string(-12_500, currency: .xof)
        #expect(text.hasPrefix("−"))
    }

    @Test("Saisie FCFA : espaces ignorés, décimales refusées")
    func parsesFCFA() {
        #expect(MoneyFormatter.parse("230 000", currency: .xof) == 230_000)
        #expect(MoneyFormatter.parse("1 667", currency: .xof) == 1_667)
        #expect(MoneyFormatter.parse("", currency: .xof) == nil)
        #expect(MoneyFormatter.parse("abc", currency: .xof) == nil)
    }

    @Test("Saisie euro : virgule décimale convertie en centimes")
    func parsesEuro() {
        #expect(MoneyFormatter.parse("12,50", currency: .eur) == 1_250)
        #expect(MoneyFormatter.parse("12.5", currency: .eur) == 1_250)
        #expect(MoneyFormatter.parse("0,005", currency: .eur) == 1)
    }

    @Test("Budget d'exemple : total prévu et reste prévisionnel")
    func exampleBudget() {
        let categories: [Int64] = [240_000, 35_000, 1_667, 15_000, 120_000, 20_000, 100_000]
        let rentProvision: Int64 = 230_000
        let planned = categories.reduce(0, +) + rentProvision
        #expect(planned == 761_667)
        #expect(1_000_000 - planned == 238_333)
    }
}

@Suite("Périodes et paliers")
struct PeriodTests {
    @Test("La semaine commence le lundi")
    func weekStartsMonday() {
        let period = AnalysisPeriod(.week)
        let start = period.interval().start
        #expect(Calendar.rise.component(.weekday, from: start) == 2)
    }

    @Test("Palier Recovery suivant")
    func nextMilestone() {
        let summary = RecoverySummary(daysWithoutBet: 12, urgesOvercome: 0, avoidedAmount: 0, betSpendingThisMonth: 0, betSpendingLastMonth: 0)
        #expect(summary.nextMilestone == 14)
        #expect(summary.previousMilestone == 7)
    }
}
