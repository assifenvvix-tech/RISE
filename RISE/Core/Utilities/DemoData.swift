import Foundation

/// Données de démonstration basées sur le budget d'exemple du cahier des charges.
/// Utilisées uniquement pour les aperçus Xcode et les captures d'écran automatiques,
/// jamais mélangées aux données réelles de l'utilisateur.
enum DemoData {
    private static let calendar = Calendar.rise

    private static func daysAgo(_ days: Int, hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: .now)) ?? .now
        return calendar.date(bySettingHour: hour, minute: 15, second: 0, of: day) ?? day
    }

    private static func monthsAgo(_ months: Int) -> Date {
        calendar.date(byAdding: .month, value: -months, to: calendar.startOfMonth(for: .now)) ?? .now
    }

    // MARK: Dépenses

    static let expenses = ExpensesSnapshot(
        totalExpenses: 312_700,
        totalIncome: 1_000_000,
        entries: [
            EntryItem(id: UUID(), title: "Marché", categoryName: "Alimentation", systemImage: "cart", color: .emerald, amount: 18_500, kind: .expense, date: daysAgo(0, hour: 10)),
            EntryItem(id: UUID(), title: "Plein d'essence", categoryName: "Transport et carburant", systemImage: "fuelpump", color: .gold, amount: 30_000, kind: .expense, date: daysAgo(0, hour: 8)),
            EntryItem(id: UUID(), title: "Forfait mobile", categoryName: "Internet et télécoms", systemImage: "wifi", color: .sky, amount: 15_000, kind: .expense, date: daysAgo(1, hour: 19)),
            EntryItem(id: UUID(), title: "Épargne de sécurité", categoryName: "Épargne", systemImage: "banknote", color: .teal, amount: 50_000, kind: .savingDeposit, date: daysAgo(1, hour: 9)),
            EntryItem(id: UUID(), title: "Pharmacie", categoryName: "Santé et pharmacie", systemImage: "cross.case", color: .coral, amount: 7_200, kind: .expense, date: daysAgo(2, hour: 17)),
            EntryItem(id: UUID(), title: "Salaire", categoryName: "Revenus", systemImage: "briefcase", color: .emerald, amount: 1_000_000, kind: .income, date: daysAgo(3, hour: 9)),
            EntryItem(id: UUID(), title: "Loyer", categoryName: "Logement", systemImage: "house", color: .gold, amount: 230_000, kind: .provisionDeposit, date: daysAgo(3, hour: 10)),
        ],
        budgets: [
            CategoryBudgetItem(id: UUID(), name: "Alimentation", systemImage: "cart", color: .emerald, spent: 142_000, budget: 240_000),
            CategoryBudgetItem(id: UUID(), name: "Transport et carburant", systemImage: "fuelpump", color: .gold, spent: 105_000, budget: 120_000),
            CategoryBudgetItem(id: UUID(), name: "Électricité", systemImage: "bolt", color: .plum, spent: 38_500, budget: 35_000),
            CategoryBudgetItem(id: UUID(), name: "Internet et télécoms", systemImage: "wifi", color: .sky, spent: 15_000, budget: 15_000),
            CategoryBudgetItem(id: UUID(), name: "Santé et pharmacie", systemImage: "cross.case", color: .coral, spent: 7_200, budget: 20_000),
            CategoryBudgetItem(id: UUID(), name: "Eau", systemImage: "drop", color: .teal, spent: 0, budget: 1_667),
            CategoryBudgetItem(id: UUID(), name: "Imprévus", systemImage: "exclamationmark.triangle", color: .slate, spent: 4_700, budget: 100_000),
        ]
    )

    // MARK: Recovery

    static let recovery = RecoverySnapshot(
        monthlyCost: 60_000,
        pastSpending: 1_440_000,
        summary: RecoverySummary(daysWithoutBet: 12, urgesOvercome: 7, avoidedAmount: 85_000, betSpendingThisMonth: 5_000, betSpendingLastMonth: 60_000),
        longestStreak: 12,
        urgesTotal: 8,
        weeklyLimit: nil,
        betSpendingThisWeek: 0,
        events: [
            RecoveryEvent(id: UUID(), date: daysAgo(0, hour: 21), kind: .urgeOvercome, title: "Envie surmontée", detail: "Match du soir. Marche de 20 minutes à la place. 10 000 FCFA gardés."),
            RecoveryEvent(id: UUID(), date: daysAgo(5), kind: .milestone, title: "Palier atteint : 7 jours", detail: "Une semaine complète sans pari."),
            RecoveryEvent(id: UUID(), date: daysAgo(6, hour: 22), kind: .urgeOvercome, title: "Envie surmontée", detail: "Fatigue après le travail. Appel à un ami."),
            RecoveryEvent(id: UUID(), date: daysAgo(12, hour: 23), kind: .bet, title: "Reprise du parcours", detail: "Une mise de 5 000 FCFA. Le compteur repart, tes progrès restent."),
        ]
    )

    static var coachTips: [CoachTip] {
        CoachService().tips(for: CoachContext(
            addiction: .sportsBetting, name: "Paris sportifs", mode: .stop, frequency: .severalPerWeek,
            monthlyCost: 60_000, pastSpending: 1_440_000, daysWithout: 12, longestStreak: 12, nextMilestone: 14,
            urgesTotal: 8, urgesOvercome: 7, avoidedAmount: 85_000, weeklyLimit: nil, spentThisWeek: 0,
            riskiestSlot: VulnerabilitySlot(weekday: 6, dayPart: .evening, count: 4), frequentMood: .bored,
            goalName: "Voyage", goalRemaining: 480_000
        ), currency: .xof)
    }

    // MARK: Objectifs

    static let goals = GoalsSnapshot(
        goals: [
            GoalItem(id: UUID(), name: "Épargne de sécurité", systemImage: "shield", color: .emerald, saved: 450_000, target: 1_500_000, targetDate: calendar.date(byAdding: .month, value: 10, to: .now)),
            GoalItem(id: UUID(), name: "Voyage", systemImage: "airplane", color: .sky, saved: 120_000, target: 600_000, targetDate: calendar.date(byAdding: .month, value: 8, to: .now)),
            GoalItem(id: UUID(), name: "Voiture", systemImage: "car", color: .plum, saved: 800_000, target: 4_000_000, targetDate: calendar.date(byAdding: .year, value: 2, to: .now)),
        ],
        provisions: [
            ProvisionItem(id: UUID(), name: "Loyer annuel", systemImage: "house", reserve: -2_070_000, totalAmount: 2_760_000, monthlyAmount: 230_000, dueDate: calendar.date(byAdding: .month, value: 9, to: .now)),
        ]
    )

    // MARK: Analyses

    static let analytics: AnalyticsSnapshot = {
        let spending: [Int64] = [705_000, 690_000, 742_000, 668_000, 701_000, 655_000, 612_000, 598_000, 640_000, 585_000, 560_000, 542_700]
        let savings: [Int64] = [80_000, 110_000, 130_000, 170_000, 190_000, 240_000, 270_000, 300_000, 330_000, 370_000, 400_000, 450_000]
        let betting: [Int64] = [95_000, 110_000, 80_000, 120_000, 90_000, 85_000, 70_000, 60_000, 45_000, 60_000, 25_000, 5_000]
        let months = (0..<12).map { monthsAgo(11 - $0) }
        return AnalyticsSnapshot(
            categoryShares: [
                CategoryShare(id: UUID(), name: "Alimentation", color: .emerald, amount: 142_000),
                CategoryShare(id: UUID(), name: "Transport", color: .gold, amount: 105_000),
                CategoryShare(id: UUID(), name: "Électricité", color: .plum, amount: 38_500),
                CategoryShare(id: UUID(), name: "Internet", color: .sky, amount: 15_000),
                CategoryShare(id: UUID(), name: "Santé", color: .coral, amount: 7_200),
                CategoryShare(id: UUID(), name: "Paris sportifs", color: .indigo, amount: 5_000),
            ],
            monthlySpending: zip(months, spending).map { MonthlyValue(month: $0, value: $1) },
            monthlyIncome: months.map { MonthlyValue(month: $0, value: 1_000_000) },
            savings: zip(months, savings).map { MonthlyValue(month: $0, value: $1) },
            budgetComparisons: [
                BudgetComparison(id: UUID(), name: "Alimentation", planned: 240_000, actual: 142_000),
                BudgetComparison(id: UUID(), name: "Carburant", planned: 120_000, actual: 105_000),
                BudgetComparison(id: UUID(), name: "Électricité", planned: 35_000, actual: 38_500),
                BudgetComparison(id: UUID(), name: "Imprévus", planned: 100_000, actual: 4_700),
            ],
            betting: zip(months, betting).map { MonthlyValue(month: $0, value: $1) },
            goals: goals.goals
        )
    }()
}
