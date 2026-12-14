import Foundation
import Testing
@testable import RISE

@Suite("Seuils d'alerte")
struct AlertEvaluatorTests {
    let shopping = UUID(), betting = UUID(), food = UUID()

    func rule(_ amount: Int64, all: Bool = true, categories: Set<UUID> = [], enabled: Bool = true, seconds: Int = 10) -> AlertRuleValue {
        AlertRuleValue(id: UUID(), amount: amount, isEnabled: enabled, appliesToAllCategories: all, categoryIDs: categories, reflectionSeconds: seconds, message: "")
    }

    @Test("Une dépense égale au seuil déclenche l'alerte")
    func equalTriggers() {
        let triggered = AlertEvaluator.triggeredRule(amount: 30_000, kind: .expense, categoryID: shopping, rules: [rule(30_000)])
        #expect(triggered?.amount == 30_000)
    }

    @Test("Une dépense sous le seuil ne déclenche rien")
    func belowDoesNotTrigger() {
        #expect(AlertEvaluator.triggeredRule(amount: 29_999, kind: .expense, categoryID: shopping, rules: [rule(30_000)]) == nil)
    }

    @Test("Les revenus et l'épargne ne déclenchent jamais d'alerte")
    func onlyExpenses() {
        for kind in [EntryKind.income, .savingDeposit, .provisionDeposit, .provisionPayment] {
            #expect(AlertEvaluator.triggeredRule(amount: 1_000_000, kind: kind, categoryID: nil, rules: [rule(5_000)]) == nil)
        }
    }

    @Test("Un seuil limité à certaines catégories ignore les autres")
    func categoryScope() {
        let rules = [rule(5_000, all: false, categories: [betting])]
        #expect(AlertEvaluator.triggeredRule(amount: 10_000, kind: .expense, categoryID: betting, rules: rules) != nil)
        #expect(AlertEvaluator.triggeredRule(amount: 10_000, kind: .expense, categoryID: food, rules: rules) == nil)
    }

    @Test("Un seuil désactivé est ignoré")
    func disabled() {
        #expect(AlertEvaluator.triggeredRule(amount: 100_000, kind: .expense, categoryID: food, rules: [rule(5_000, enabled: false)]) == nil)
    }

    @Test("Plusieurs seuils atteints : le plus élevé l'emporte")
    func highestWins() {
        let rules = [rule(10_000), rule(50_000), rule(100_000)]
        #expect(AlertEvaluator.triggeredRule(amount: 60_000, kind: .expense, categoryID: food, rules: rules)?.amount == 50_000)
    }

    @Test("En modification, l'alerte ne revient que si le montant augmente")
    func editing() {
        let rules = [rule(30_000)]
        #expect(AlertEvaluator.triggeredRule(amount: 40_000, kind: .expense, categoryID: food, previousAmount: 40_000, rules: rules) == nil)
        #expect(AlertEvaluator.triggeredRule(amount: 45_000, kind: .expense, categoryID: food, previousAmount: 40_000, rules: rules) != nil)
    }
}

@Suite("Saisie des montants")
struct AmountInputTests {
    @Test("Séparateurs de milliers ajoutés pendant la saisie")
    func groupsThousands() {
        let formatted = MoneyFormatter.formatInput("230000", currency: .xof)
        #expect(formatted.filter(\.isNumber) == "230000")
        #expect(formatted.count == 7)
        #expect(MoneyFormatter.parse(formatted, currency: .xof) == 230_000)
    }

    @Test("Pas de décimales en FCFA, deux en euro")
    func decimals() {
        #expect(MoneyFormatter.formatInput("12,5", currency: .xof).filter(\.isNumber) == "125")
        #expect(MoneyFormatter.formatInput("12,567", currency: .eur) == "12,56")
    }

    @Test("Un montant existant se retrouve à l'identique dans le champ")
    func roundTrip() {
        for value: Int64 in [1, 1_667, 230_000, 2_760_000] {
            #expect(MoneyFormatter.parse(MoneyFormatter.inputString(value, currency: .xof), currency: .xof) == value)
        }
        #expect(MoneyFormatter.parse(MoneyFormatter.inputString(1_250, currency: .eur), currency: .eur) == 1_250)
    }
}
