import Foundation
import Observation

/// Destinations accessibles depuis l'Accueil, les notifications ou d'autres écrans.
enum AppRoute: String, Equatable, Sendable {
    case home, expenses, budgets, addEntry, recovery, urge, goals, analytics

    var tab: AppTab {
        switch self {
        case .home: .home
        case .expenses, .budgets, .addEntry, .goals, .analytics: .money
        case .recovery, .urge: .recovery
        }
    }

    /// Route ouverte quand on touche une notification RISE.
    init?(notificationIdentifier id: String) {
        switch id {
        case NotificationService.Identifier.dailyReminder: self = .addEntry
        case NotificationService.Identifier.weeklyReview: self = .budgets
        case NotificationService.Identifier.goalReminder: self = .goals
        case NotificationService.Identifier.payday, NotificationService.Identifier.evening: self = .home
        case _ where id.hasPrefix(NotificationService.Identifier.recoveryPrefix): self = .recovery
        case _ where id.hasPrefix(NotificationService.Identifier.budgetPrefix): self = .budgets
        case _ where id.hasPrefix(NotificationService.Identifier.waitPrefix): self = .home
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
    /// Action en attente, consommée par l'onglet concerné (ouvrir la saisie, une envie, une rubrique d'Argent).
    private(set) var pending: AppRoute?

    func open(_ route: AppRoute) {
        selectedTab = route.tab
        pending = (route == .home || route == .recovery) ? nil : route
    }

    /// Renvoie vrai et efface l'action si elle correspond.
    func consume(_ route: AppRoute) -> Bool {
        guard pending == route else { return false }
        pending = nil
        return true
    }
}
