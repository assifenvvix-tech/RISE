import Foundation

/// Toutes les valeurs affichées par l'Accueil, déjà calculées.
/// L'écran ne fait aucun calcul : il reçoit un instantané produit par les services (étape 3).
struct HomeSnapshot: Equatable {
    var userName: String
    var period: AnalysisPeriod
    /// Budget prévu du mois : budgets de catégories + mensualités de provisions.
    var plannedBudget: Int64
    /// Dépenses courantes du mois (hors paiements de provisions).
    var currentSpending: Int64
    /// Versements aux provisions effectués ce mois.
    var provisionDeposits: Int64
    var income: Int64
    /// Épargne totale constituée (objectifs + épargne libre).
    var savingsTotal: Int64
    var savingsThisMonth: Int64
    /// Somme des réserves de toutes les provisions (peut être négative : « à reconstituer »).
    var provisionsTotal: Int64
    var pendingProvisions: [PendingProvisionItem]
    var goals: [GoalProgressItem]
    var recovery: RecoverySummary?
    /// Dernières opérations enregistrées (cinq au maximum).
    var recentEntries: [EntryItem] = []
    /// Le rêve confié à RISE (objectif de vie), s'il existe.
    var lifeGoal: LifeGoalItem? = nil
    /// Victoires du mois : envies refusées et argent gardé.
    var victories = VictorySummary(refusedCount: 0, keptAmount: 0)
    /// Envies mises en attente (règle des 24 heures).
    var waitingUrges: [WaitingUrgeItem] = []
    /// Carte « Tiens bon » affichée le jour de paie et les deux jours suivants.
    var payday: PaydayItem? = nil
    /// Jauge des dépenses du mois : une part par catégorie, les réserves, et ce qui reste du budget.
    /// Tant que rien n'est dépensé, ce sont les budgets prévus.
    var spendingShares: [CategoryShare] = []
    var sharesArePlanned = false

    /// Montant consommé sur le budget du mois.
    var consumed: Int64 { currentSpending + provisionDeposits }
    /// Solde budgétaire restant.
    var remaining: Int64 { plannedBudget - consumed }
    /// Taux d'utilisation du budget (0,5 = 50 %).
    var usageRatio: Double {
        plannedBudget > 0 ? Double(consumed) / Double(plannedBudget) : 0
    }

    static func empty(userName: String = "", period: AnalysisPeriod = AnalysisPeriod(.month)) -> HomeSnapshot {
        HomeSnapshot(
            userName: userName, period: period, plannedBudget: 0, currentSpending: 0,
            provisionDeposits: 0, income: 0, savingsTotal: 0, savingsThisMonth: 0,
            provisionsTotal: 0, pendingProvisions: [], goals: [], recovery: nil
        )
    }
}

/// Envie de dépenser mise en attente 24 heures.
struct WaitingUrgeItem: Identifiable, Equatable {
    let id: UUID
    var label: String
    var amount: Int64
    var remindAt: Date
    /// Vrai quand les 24 heures sont passées : c'est le moment de décider.
    var isDue: Bool
}

/// Versement mensuel de provision à confirmer.
struct PendingProvisionItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var amount: Int64
}

/// Progression d'un objectif d'épargne.
struct GoalProgressItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var systemImage: String
    var saved: Int64
    var target: Int64
    var targetDate: Date?

    var progress: Double { target > 0 ? Double(saved) / Double(target) : 0 }
}

/// Résumé du parcours Recovery affiché sur l'Accueil.
struct RecoverySummary: Equatable {
    var daysWithoutBet: Int
    var urgesOvercome: Int
    var avoidedAmount: Int64
    var betSpendingThisMonth: Int64
    var betSpendingLastMonth: Int64
    /// Addiction concernée et son nom affiché.
    var addiction: AddictionKind = .sportsBetting
    var name: String = AddictionKind.sportsBetting.label

    /// Paliers célébrés dans le parcours, en jours.
    static let milestones = [1, 3, 7, 14, 30, 60, 90, 180, 365]

    var nextMilestone: Int {
        Self.milestones.first { $0 > daysWithoutBet } ?? (daysWithoutBet / 365 + 1) * 365
    }

    var previousMilestone: Int {
        Self.milestones.last { $0 <= daysWithoutBet } ?? 0
    }

    /// Progression vers le prochain palier.
    var milestoneProgress: Double {
        let span = nextMilestone - previousMilestone
        return span > 0 ? Double(daysWithoutBet - previousMilestone) / Double(span) : 0
    }
}

extension HomeSnapshot {
    /// Données d'aperçu basées sur le budget d'exemple du cahier des charges.
    static let preview = HomeSnapshot(
        userName: "Bob",
        period: AnalysisPeriod(.month),
        plannedBudget: 761_667,
        currentSpending: 312_700,
        provisionDeposits: 230_000,
        income: 1_000_000,
        savingsTotal: 450_000,
        savingsThisMonth: 50_000,
        provisionsTotal: -2_070_000,
        pendingProvisions: [PendingProvisionItem(id: UUID(), name: "Loyer", amount: 230_000)],
        goals: [
            GoalProgressItem(id: UUID(), name: "Épargne de sécurité", systemImage: "shield", saved: 450_000, target: 1_500_000),
            GoalProgressItem(id: UUID(), name: "Voyage", systemImage: "airplane", saved: 120_000, target: 600_000),
        ],
        recovery: RecoverySummary(
            daysWithoutBet: 12, urgesOvercome: 7, avoidedAmount: 85_000,
            betSpendingThisMonth: 5_000, betSpendingLastMonth: 60_000
        ),
        recentEntries: Array(DemoData.expenses.entries.sorted { $0.date > $1.date }.prefix(5)),
        lifeGoal: LifeGoalItem(
            id: UUID(), name: "Ouvrir mon commerce", systemImage: "storefront", saved: 450_000, target: 3_000_000,
            targetDate: Calendar.rise.date(byAdding: .year, value: 2, to: .now), photoData: nil
        ),
        victories: VictorySummary(refusedCount: 6, keptAmount: 85_000)
    )
}

/// Jour de paie en cours : RISE propose de mettre de côté pour le rêve avant tout le reste.
struct PaydayItem: Equatable {
    /// Jour de paie concerné (début de la période de trois jours).
    var date: Date
    /// Somme à mettre de côté ce mois-ci pour tenir la date du rêve (nil sans rêve daté).
    var suggestedAmount: Int64?
    var dreamName: String?
}
