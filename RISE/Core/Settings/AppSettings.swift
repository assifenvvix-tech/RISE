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
    static let largeExpenseNotificationsEnabled = "largeExpenseNotificationsEnabled"
    static let goalRemindersEnabled = "goalRemindersEnabled"
    static let recoveryEncouragementEnabled = "recoveryEncouragementEnabled"
    static let lastExportDate = "lastExportDate"

    /// Toutes les clés exportées avec les données.
    static let exported: [String] = [
        userName, currencyCode, appearance, plannedMonthlyIncome, biometricLockEnabled, hideInAppSwitcher,
        trustedContactName, trustedContactDetail, dailyReminderEnabled, dailyReminderTime, weeklyReviewEnabled,
        budgetAlertsEnabled, largeExpenseNotificationsEnabled, goalRemindersEnabled, recoveryEncouragementEnabled,
    ]
}
