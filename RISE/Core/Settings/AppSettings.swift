import Foundation

/// Clés des réglages simples, stockés dans UserDefaults (@AppStorage).
/// Les données financières et Recovery, elles, sont dans SwiftData.
enum SettingsKey {
    static let userName = "userName"
    static let currencyCode = "currencyCode"
    static let appearance = "appearance"
    static let plannedMonthlyIncome = "plannedMonthlyIncome"
    static let onboardingCompleted = "onboardingCompleted"
    static let biometricLockEnabled = "biometricLockEnabled"
    static let hideInAppSwitcher = "hideInAppSwitcher"
    static let trustedContactName = "trustedContactName"
    static let trustedContactDetail = "trustedContactDetail"
    static let dailyReminderEnabled = "dailyReminderEnabled"
    static let dailyReminderTime = "dailyReminderTime"
    static let weeklyReviewEnabled = "weeklyReviewEnabled"
    static let budgetAlertsEnabled = "budgetAlertsEnabled"
    static let goalRemindersEnabled = "goalRemindersEnabled"
    static let recoveryEncouragementEnabled = "recoveryEncouragementEnabled"
    static let lastExportDate = "lastExportDate"
    /// Vrai quand la carte « Rappels et Face ID » de l'accueil a été traitée (activée ou « Plus tard »).
    static let setupPromptDone = "setupPromptDone"
    /// Ton de l'assistant RISE : doux ou franc (voir AssistantTone).
    static let assistantTone = "assistantTone"
    /// Activité de la personne (voir Occupation).
    static let occupation = "occupation"
    /// Jour de paie (1 à 31), 0 si aucun jour fixe.
    static let payday = "payday"
    /// Rappel « Tiens bon » le jour de paie (activé par défaut quand un jour est donné).
    static let paydayReminderEnabled = "paydayReminderEnabled"
    /// Date (« 2026-12-25 ») du dernier jour de paie dont la carte d'accueil a été traitée.
    static let paydayCardHandled = "paydayCardHandled"

    /// Toutes les clés exportées avec les données.
    static let exported: [String] = [
        userName, currencyCode, appearance, plannedMonthlyIncome, biometricLockEnabled, hideInAppSwitcher,
        trustedContactName, trustedContactDetail, dailyReminderEnabled, dailyReminderTime, weeklyReviewEnabled,
        budgetAlertsEnabled, goalRemindersEnabled, recoveryEncouragementEnabled, assistantTone,
        occupation, payday, paydayReminderEnabled,
    ]
}
