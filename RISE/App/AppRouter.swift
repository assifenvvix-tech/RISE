import Foundation
import Observation

/// Destinations accessibles depuis l'Accueil, les notifications ou d'autres écrans.
enum AppRoute: String, Equatable, Sendable {
    case home, expenses, budgets, addEntry, recovery, urge, goals, analytics

    var tab: AppTab {
        switch self {
        case .home: .home
        case .expenses, .budgets, .addEntry: .expenses
        case .recovery, .urge: .recovery
        case .goals: .goals
        case .analytics: .analytics
        }
    }

    /// Route ouverte quand on touche une notification RISE.
    init?(notificationIdentifier id: String) {
        switch id {
        case NotificationService.Identifier.dailyReminder: self = .addEntry
        case NotificationService.Identifier.weeklyReview: self = .budgets
        case NotificationService.Identifier.goalReminder: self = .goals
        case _ where id.hasPrefix(NotificationService.Identifier.recoveryPrefix): self = .recovery
        case _ where id.hasPrefix(NotificationService.Identifier.budgetPrefix): self = .budgets
        default: return nil
        }
    }
}

/// Navigation entre les onglets : un seul point d'entrée pour relier les modules.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    var selectedTab: AppTab = .home
    /// Action en attente, consommée par l'onglet concerné (ouvrir la saisie, l'envie de parier, les budgets).
    private(set) var pending: AppRoute?

    func open(_ route: AppRoute) {
        selectedTab = route.tab
        pending = (route == .budgets || route == .addEntry || route == .urge || route == .expenses) ? route : nil
    }

    /// Renvoie vrai et efface l'action si elle correspond.
    func consume(_ route: AppRoute) -> Bool {
        guard pending == route else { return false }
        pending = nil
        return true
    }
}
