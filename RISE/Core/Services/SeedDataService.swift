import Foundation
import SwiftData

/// Catégories initiales et budget d'exemple du cahier des charges.
enum SeedDataService {
    struct CategorySeed {
        let name: String
        let symbol: String
        let color: CategoryColorToken
        var kind: CategoryKind = .expense
        var role: CategoryRole = .standard
    }

    static let expenseCategories: [CategorySeed] = [
        CategorySeed(name: "Logement", symbol: "house", color: .gold),
        CategorySeed(name: "Alimentation", symbol: "cart", color: .emerald),
        CategorySeed(name: "Transport et carburant", symbol: "fuelpump", color: .amber),
        CategorySeed(name: "Électricité", symbol: "bolt", color: .plum),
        CategorySeed(name: "Eau", symbol: "drop", color: .teal),
        CategorySeed(name: "Internet et télécoms", symbol: "wifi", color: .sky),
        CategorySeed(name: "Santé et pharmacie", symbol: "cross.case", color: .coral),
        CategorySeed(name: "Loisirs", symbol: "gamecontroller", color: .pink),
        CategorySeed(name: "Shopping", symbol: "bag", color: .plum),
        CategorySeed(name: "Paris sportifs", symbol: "sportscourt", color: .indigo, role: .betting),
        CategorySeed(name: "Épargne", symbol: "banknote", color: .teal, role: .savings),
        CategorySeed(name: "Imprévus", symbol: "exclamationmark.triangle", color: .slate),
        CategorySeed(name: "Autres", symbol: "ellipsis.circle", color: .slate),
    ]

    static let incomeCategories: [CategorySeed] = [
        CategorySeed(name: "Salaire", symbol: "briefcase", color: .emerald, kind: .income),
        CategorySeed(name: "Revenus complémentaires", symbol: "plus.circle", color: .sky, kind: .income),
        CategorySeed(name: "Autres revenus", symbol: "ellipsis.circle", color: .slate, kind: .income),
    ]

    /// Crée les catégories initiales si aucune catégorie n'existe encore.
    @discardableResult
    static func seedCategoriesIfNeeded(in context: ModelContext) throws -> Bool {
        let count = try context.fetchCount(FetchDescriptor<BudgetCategory>())
        guard count == 0 else { return false }
        for (index, seed) in (expenseCategories + incomeCategories).enumerated() {
            context.insert(BudgetCategory(name: seed.name, symbolName: seed.symbol, color: seed.color, kind: seed.kind, role: seed.role, sortOrder: index))
        }
        try context.save()
        return true
    }

    /// Budget d'exemple (en FCFA) : 761 667 prévus dont 230 000 de provision loyer.
    static let exampleBudget: [(category: String, amount: Int64)] = [
        ("Alimentation", 240_000),
        ("Électricité", 35_000),
        ("Eau", 1_667),
        ("Internet et télécoms", 15_000),
        ("Transport et carburant", 120_000),
        ("Santé et pharmacie", 20_000),
        ("Imprévus", 100_000),
    ]
    static let exampleIncome: Int64 = 1_000_000
    static let exampleRentMonthly: Int64 = 230_000

    /// Applique le budget d'exemple au mois courant (montants exprimés dans l'unité principale de la devise).
    /// Seuil d'alerte proposé d'office : 50 000 FCFA, comme dans le cahier des charges.
    /// Pour les autres monnaies, aucun seuil n'est créé : chacun définit le sien dans Paramètres.
    static func defaultAlertAmount(for currency: Currency) -> Int64? {
        currency.code == Currency.xof.code || currency.code == Currency.xaf.code ? 50_000 * currency.minorUnitsPerMajor : nil
    }

    /// Crée le seuil d'alerte par défaut à la fin de l'accueil, s'il n'existe encore aucun seuil.
    static func addDefaultAlertRuleIfNeeded(in context: ModelContext, currency: Currency) throws {
        guard let amount = defaultAlertAmount(for: currency), try context.fetchCount(FetchDescriptor<AlertRule>()) == 0 else { return }
        context.insert(AlertRule(amount: amount))
    }

    static func applyExampleBudget(in context: ModelContext, currency: Currency, now: Date = .now, calendar: Calendar = .rise) throws {
        try seedCategoriesIfNeeded(in: context)
        let categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        let month = calendar.monthKey(for: now)
        let factor = currency.minorUnitsPerMajor
        for line in exampleBudget {
            guard let category = categories.first(where: { $0.name == line.category }) else { continue }
            if let existing = (category.budgetLines ?? []).first(where: { $0.startMonth == month }) {
                existing.amount = line.amount * factor
            } else {
                context.insert(BudgetLine(amount: line.amount * factor, startMonth: month, category: category))
            }
        }
        let existingRent = try context.fetch(FetchDescriptor<Provision>()).contains { $0.name == "Loyer annuel" && !$0.isArchived }
        let rent = Provision(
            name: "Loyer annuel",
            symbolName: "house",
            totalAmount: exampleRentMonthly * 12 * factor,
            monthlyAmount: exampleRentMonthly * factor,
            dueDate: calendar.date(byAdding: .year, value: 1, to: calendar.startOfMonth(for: now)),
            recurrence: .yearly,
            startMonth: month
        )
        // Mis de côté automatiquement chaque mois : une confirmation de moins à faire.
        rent.autoDeposit = true
        if !existingRent { context.insert(rent) }
        UserDefaults.standard.set(Int(exampleIncome * factor), forKey: SettingsKey.plannedMonthlyIncome)
        try context.save()
    }

    /// Applique au mois courant les dépenses prévues données à l'inscription (montants en unités mineures).
    /// Le loyer devient une ligne « Logement », ou une réserve « Loyer annuel » s'il est payé en une fois pour l'année.
    /// Les catégories manquantes (ex. « Aide à la famille », lignes ajoutées à la main) sont créées.
    static func applyMonthlyPlan(_ plan: MonthlyPlan, in context: ModelContext, now: Date = .now, calendar: Calendar = .rise) throws {
        try seedCategoriesIfNeeded(in: context)
        var categories = try context.fetch(FetchDescriptor<BudgetCategory>())
        let month = calendar.monthKey(for: now)

        func category(named name: String, symbol: String) -> BudgetCategory {
            if let found = categories.first(where: { $0.kind == .expense && $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                return found
            }
            let order = (categories.map(\.sortOrder).max() ?? 0) + 1
            let color: CategoryColorToken = name == PlannedExpense.familyCategory ? .coral : .slate
            let created = BudgetCategory(name: name, symbolName: symbol, color: color, kind: .expense, sortOrder: order)
            context.insert(created)
            categories.append(created)
            return created
        }

        func setLine(_ amount: Int64, for category: BudgetCategory) {
            if let existing = (category.budgetLines ?? []).first(where: { $0.startMonth == month }) {
                existing.amount = amount
            } else {
                context.insert(BudgetLine(amount: amount, startMonth: month, category: category))
            }
        }

        for expense in plan.filledExpenses {
            let name = expense.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            setLine(expense.amount, for: category(named: name, symbol: expense.symbol))
        }

        if plan.rent > 0 {
            if plan.rentPaidYearly {
                let exists = try context.fetch(FetchDescriptor<Provision>()).contains { $0.name == "Loyer annuel" && !$0.isArchived }
                if !exists {
                    let rent = Provision(
                        name: "Loyer annuel", symbolName: "house",
                        totalAmount: plan.rent * 12, monthlyAmount: plan.rent,
                        dueDate: calendar.date(byAdding: .year, value: 1, to: calendar.startOfMonth(for: now)),
                        recurrence: .yearly, startMonth: month
                    )
                    // Mis de côté automatiquement chaque mois : une confirmation de moins à faire.
                    rent.autoDeposit = true
                    context.insert(rent)
                }
            } else {
                setLine(plan.rent, for: category(named: "Logement", symbol: "house"))
            }
        }
        try context.save()
    }
}
