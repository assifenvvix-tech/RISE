import Foundation

extension LedgerEntry {
    /// Copie « valeur » pour les calculs.
    var value: EntryValue {
        EntryValue(
            amount: amount, kind: kind, date: date,
            categoryID: category?.uuid, categoryRole: category?.role,
            goalID: goal?.uuid, provisionID: provision?.uuid
        )
    }
}

extension BudgetLine {
    var value: BudgetLineValue? {
        guard let categoryID = category?.uuid else { return nil }
        return BudgetLineValue(categoryID: categoryID, amount: amount, startMonth: startMonth)
    }
}

extension Provision {
    var value: ProvisionValue {
        ProvisionValue(id: uuid, monthlyAmount: monthlyAmount, startMonth: startMonth, isArchived: isArchived)
    }
}
