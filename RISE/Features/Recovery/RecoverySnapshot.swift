import Foundation

/// Type d'événement du journal Recovery.
enum RecoveryEventKind: Equatable, Sendable {
    case urgeOvercome
    case bet
    case milestone
}

/// Événement du journal : envie surmontée, pari, palier atteint.
struct RecoveryEvent: Identifiable, Equatable {
    let id: UUID
    var date: Date
    var kind: RecoveryEventKind
    var title: String
    var detail: String
}

/// Tout ce qu'affiche l'onglet Recovery.
struct RecoverySnapshot: Equatable {
    var addiction: AddictionKind = .sportsBetting
    var name: String = AddictionKind.sportsBetting.label
    /// Coût mensuel estimé par le questionnaire (0 s'il n'a pas été rempli).
    var monthlyCost: Int64 = 0
    /// Total estimé déjà dépensé avant de commencer.
    var pastSpending: Int64 = 0
    var summary: RecoverySummary
    var longestStreak: Int
    var urgesTotal: Int
    /// Limite de mises par semaine choisie dans le plan (mode « réduire »), si définie.
    var weeklyLimit: Int64?
    var betSpendingThisWeek: Int64
    var events: [RecoveryEvent]

    static let empty = RecoverySnapshot(
        summary: RecoverySummary(daysWithoutBet: 0, urgesOvercome: 0, avoidedAmount: 0, betSpendingThisMonth: 0, betSpendingLastMonth: 0),
        longestStreak: 0, urgesTotal: 0, weeklyLimit: nil, betSpendingThisWeek: 0, events: []
    )

    /// Message d'encouragement, jamais culpabilisant.
    var encouragement: String {
        switch summary.daysWithoutBet {
        case 0: "Aujourd'hui est un bon jour pour recommencer. Un pas à la fois."
        case 1..<7: "Les premiers jours sont les plus exigeants. Tu tiens bon."
        case 7..<30: "Plus d'une semaine : tes nouvelles habitudes prennent forme."
        case 30..<90: "Un mois et plus. Ton argent travaille enfin pour toi."
        default: "Un vrai changement de vie. Sois fier du chemin parcouru."
        }
    }
}
