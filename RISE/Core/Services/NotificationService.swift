import Foundation
import UserNotifications

/// Notifications locales de RISE. Aucune notification ne passe par un serveur.
/// Chaque type est désactivable dans Paramètres > Notifications.
@MainActor
enum NotificationService {
    enum Identifier {
        static let dailyReminder = "rise.daily-reminder"
        static let weeklyReview = "rise.weekly-review"
        static let goalReminder = "rise.goal-reminder"
        static let recoveryPrefix = "rise.recovery."
        static let budgetPrefix = "rise.budget."
        /// Relance de la règle des 24 heures (« rise.wait.<uuid> »).
        static let waitPrefix = "rise.wait."
        /// « Tiens bon » du jour de paie.
        static let payday = "rise.payday"
        /// Bilan du soir (1.4).
        static let evening = "rise.evening"
    }

    private static var center: UNUserNotificationCenter { .current() }
    private static var defaults: UserDefaults { .standard }

    /// Demande l'autorisation d'afficher des notifications. Renvoie vrai si elle est accordée.
    @discardableResult
    static func requestAuthorization() async -> Bool {
        // Les tests d'interface ne peuvent pas répondre à la fenêtre système d'autorisation.
        if LaunchOptions.isUITesting { return false }
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func isAuthorized() async -> Bool {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    /// Recalcule toutes les notifications programmées selon les réglages.
    static func reschedule() async {
        let identifiers = [Identifier.dailyReminder, Identifier.weeklyReview, Identifier.goalReminder, Identifier.payday, Identifier.evening]
            + (1...7).map { Identifier.recoveryPrefix + "\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard await isAuthorized() else { return }
        for planned in plannedNotifications(defaults: defaults) {
            schedule(id: planned.id, title: planned.title, body: planned.body, components: planned.components)
        }
    }

    /// Notification répétée prévue par les réglages (calcul pur, testable sans autorisation iOS).
    struct Planned: Equatable {
        var id: String
        var title: String
        var body: String
        var components: DateComponents
    }

    /// Liste des notifications répétées à programmer selon les réglages.
    nonisolated static func plannedNotifications(defaults: UserDefaults) -> [Planned] {
        var result: [Planned] = []
        if defaults.bool(forKey: SettingsKey.dailyReminderEnabled) {
            let stored = defaults.object(forKey: SettingsKey.dailyReminderTime) as? Int ?? 20 * 60
            let minutes = min(max(stored, 0), 24 * 60 - 1)
            result.append(Planned(
                id: Identifier.dailyReminder,
                title: "As-tu noté tes dépenses ?",
                body: "Une minute suffit pour garder une vision claire de ton mois.",
                components: DateComponents(hour: minutes / 60, minute: minutes % 60)
            ))
        }
        if defaults.object(forKey: SettingsKey.weeklyReviewEnabled) as? Bool ?? true {
            // weekday 1 = dimanche dans le calendrier grégorien.
            result.append(Planned(
                id: Identifier.weeklyReview,
                title: "Bilan de la semaine",
                body: "Jette un œil à ton budget : où en es-tu par rapport à ce que tu avais prévu ?",
                components: DateComponents(hour: 18, minute: 0, weekday: 1)
            ))
        }
        if defaults.object(forKey: SettingsKey.goalRemindersEnabled) as? Bool ?? true {
            result.append(Planned(
                id: Identifier.goalReminder,
                title: "Nouveau mois, nouveaux versements",
                body: "Pense à alimenter tes objectifs d'épargne et tes réserves.",
                components: DateComponents(day: 1, hour: 9, minute: 0)
            ))
        }
        let payday = defaults.integer(forKey: SettingsKey.payday)
        if (1...31).contains(payday), defaults.object(forKey: SettingsKey.paydayReminderEnabled) as? Bool ?? true {
            let name = defaults.string(forKey: SettingsKey.userName) ?? ""
            let tone = defaults.string(forKey: SettingsKey.assistantTone).flatMap(AssistantTone.init(rawValue:)) ?? .gentle
            let day = Payday.notificationDay(payday)
            result.append(Planned(
                id: Identifier.payday,
                // Les paies du 29 au 31 sont annoncées le 28 : iOS ne sait pas répéter « le dernier jour du mois ».
                title: day == payday ? "Jour de paie : tiens bon" : "Ta paie arrive : tiens bon",
                body: day == payday
                    ? AssistantVoice.payday(name: name, tone: tone) + " Ouvre RISE pour mettre de côté d'abord."
                    : "Ta paie arrive dans quelques jours\(name.isEmpty ? "" : ", \(name)"). Prépare-toi à tenir bon : ton rêve d'abord.",
                components: DateComponents(day: day, hour: 8, minute: 0)
            ))
        }
        if defaults.object(forKey: SettingsKey.recoveryEncouragementEnabled) as? Bool ?? true {
            let name = defaults.string(forKey: SettingsKey.userName) ?? ""
            result.append(Planned(
                id: Identifier.evening,
                title: "Ton bilan du soir",
                body: "\(name.isEmpty ? "Ta" : "\(name), ta") journée en un coup d'œil : ce que tu as tenu, ce que tu as gardé. Ouvre RISE.",
                components: DateComponents(hour: 21, minute: 30)
            ))
            for (index, message) in encouragements.enumerated() {
                // Un message par jour de la semaine (1 = dimanche … 7 = samedi), en début de soirée.
                result.append(Planned(
                    id: Identifier.recoveryPrefix + "\(index + 1)",
                    title: "RISE",
                    body: message,
                    components: DateComponents(hour: 19, minute: 30, weekday: index + 1)
                ))
            }
        }
        return result
    }

    nonisolated static let encouragements = [
        "Un dimanche sans pari est un dimanche gagné. Tu avances.",
        "Nouvelle semaine : tes objectifs t'attendent, pas les cotes.",
        "Une envie dure rarement plus de quelques minutes. Tu sais la laisser passer.",
        "Chaque mise évitée, c'est de l'argent qui reste à toi.",
        "Si l'envie arrive, ouvre RISE et prends une minute pour respirer.",
        "Le week-end approche : prévois une activité qui te fait du bien.",
        "Soirée de matchs ? Regarde pour le plaisir, ton argent reste à l'abri.",
    ]

    /// Prévient d'un budget de catégorie dépassé (une fois par catégorie et par mois).
    /// Règle des 24 heures : RISE relance la personne à l'heure dite pour décider.
    static func scheduleWaitReminder(id: UUID, label: String, amount: String, at date: Date) async {
        _ = await requestAuthorization()
        guard await isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Toujours envie ?"
        content.body = "Hier, tu voulais : \(label) (\(amount)). Tu en as encore envie ? Décide avec RISE."
        content.sound = .default
        let interval = max(date.timeIntervalSinceNow, 5)
        try? await center.add(UNNotificationRequest(identifier: Identifier.waitPrefix + id.uuidString, content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)))
    }

    static func cancelWaitReminder(id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [Identifier.waitPrefix + id.uuidString])
    }

    static func notifyBudgetExceeded(categoryName: String, categoryID: UUID, monthKey: String, overBy: String) {
        guard defaults.object(forKey: SettingsKey.budgetAlertsEnabled) as? Bool ?? true else { return }
        let id = Identifier.budgetPrefix + "\(categoryID.uuidString).\(monthKey)"
        let flagKey = "notified." + id
        guard !defaults.bool(forKey: flagKey) else { return }
        defaults.set(true, forKey: flagKey)
        let content = UNMutableNotificationContent()
        content.title = "Budget \(categoryName) dépassé"
        content.body = "Tu as dépassé ce budget de \(overBy) ce mois-ci. Pas de panique : ajuste les prochains jours."
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
    }

    private static func schedule(id: String, title: String, body: String, components: DateComponents) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

extension NotificationService {
    private static let presenter = ForegroundPresenter()

    /// Affiche aussi les notifications quand RISE est ouvert (ex. budget dépassé juste après une saisie).
    static func installForegroundPresenter() {
        center.delegate = presenter
    }
}

/// Délégué qui montre la bannière même si l'app est au premier plan.
final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// Toucher une notification ouvre l'écran correspondant (saisie, budgets, Recovery, objectifs).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let identifier = response.notification.request.identifier
        await MainActor.run {
            if let route = AppRoute(notificationIdentifier: identifier) {
                AppRouter.shared.open(route)
            }
        }
    }
}
