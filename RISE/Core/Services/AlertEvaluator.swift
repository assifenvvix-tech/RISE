import Foundation

/// Vue « valeur » d'un seuil d'alerte.
struct AlertRuleValue: Equatable, Sendable {
    var id: UUID
    var amount: Int64
    var isEnabled: Bool
    var appliesToAllCategories: Bool
    var categoryIDs: Set<UUID>
    var reflectionSeconds: Int
    var message: String
}

extension AlertRule {
    var value: AlertRuleValue {
        AlertRuleValue(
            id: uuid, amount: amount, isEnabled: isEnabled,
            appliesToAllCategories: appliesToAllCategories,
            categoryIDs: Set((categories ?? []).map(\.uuid)),
            reflectionSeconds: reflectionSeconds, message: message
        )
    }
}

/// Décide si une dépense doit déclencher un moment de réflexion.
/// RISE ne bloque jamais un paiement : elle accompagne la décision.
enum AlertEvaluator {
    /// Renvoie le seuil déclenché, ou `nil`.
    /// - Seules les dépenses déclenchent une alerte (jamais les revenus ni l'épargne).
    /// - Le seuil s'applique si le montant l'atteint ou le dépasse.
    /// - Lors d'une modification, l'alerte ne se déclenche que si le montant augmente.
    /// - Si plusieurs seuils sont atteints, le plus élevé l'emporte.
    static func triggeredRule(
        amount: Int64,
        kind: EntryKind,
        categoryID: UUID?,
        previousAmount: Int64? = nil,
        rules: [AlertRuleValue]
    ) -> AlertRuleValue? {
        guard kind == .expense, amount > 0 else { return nil }
        if let previousAmount, amount <= previousAmount { return nil }
        return rules
            .filter { rule in
                guard rule.isEnabled, rule.amount > 0, amount >= rule.amount else { return false }
                if rule.appliesToAllCategories { return true }
                guard let categoryID else { return false }
                return rule.categoryIDs.contains(categoryID)
            }
            .max { lhs, rhs in
                lhs.amount == rhs.amount ? lhs.reflectionSeconds < rhs.reflectionSeconds : lhs.amount < rhs.amount
            }
    }
}
