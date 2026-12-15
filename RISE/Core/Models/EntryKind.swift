import Foundation

/// Type d'une opération. Une seule table d'opérations porte tous les mouvements d'argent :
/// le type décide de la façon dont chaque opération entre dans les calculs.
enum EntryKind: String, CaseIterable, Codable, Sendable {
    /// Dépense courante (comptée dans les dépenses du mois).
    case expense
    /// Revenu.
    case income
    /// Versement vers l'épargne ou un objectif.
    case savingDeposit
    /// Retrait depuis l'épargne ou un objectif.
    case savingWithdrawal
    /// Versement mensuel vers une provision (compté dans le budget du mois).
    case provisionDeposit
    /// Paiement de la dépense provisionnée (jamais compté dans les dépenses du mois).
    case provisionPayment

    /// Sens de l'argent pour le portefeuille : +1 entrée, −1 sortie.
    var sign: Int64 {
        switch self {
        case .income, .savingWithdrawal: 1
        case .expense, .savingDeposit, .provisionDeposit, .provisionPayment: -1
        }
    }

    var label: String {
        switch self {
        case .expense: "Dépense"
        case .income: "Revenu"
        case .savingDeposit: "Versement épargne"
        case .savingWithdrawal: "Retrait épargne"
        case .provisionDeposit: "Versement provision"
        case .provisionPayment: "Paiement sur provision"
        }
    }
}

/// Rôle particulier d'une catégorie. Les rôles sont reconnus par le code,
/// même si l'utilisateur renomme la catégorie.
enum CategoryRole: String, CaseIterable, Codable, Sendable {
    case standard
    /// Paris sportifs (catégorie d'origine de Recovery).
    case betting
    case savings
    /// Dépenses liées à une autre addiction suivie par Recovery.
    case addiction

    /// Vrai si les dépenses de la catégorie relèvent d'une addiction suivie.
    var isAddiction: Bool { self == .betting || self == .addiction }
}

/// Catégorie de dépenses ou de revenus.
enum CategoryKind: String, CaseIterable, Codable, Sendable {
    case expense
    case income
}
