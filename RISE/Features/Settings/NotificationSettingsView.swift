import SwiftUI

/// Réglages des notifications locales. Toutes sont facultatives et désactivables.
struct NotificationSettingsView: View {
    @AppStorage(SettingsKey.dailyReminderEnabled) private var dailyReminder = false
    @AppStorage(SettingsKey.dailyReminderTime) private var dailyReminderMinutes = 20 * 60
    @AppStorage(SettingsKey.weeklyReviewEnabled) private var weeklyReview = true
    @AppStorage(SettingsKey.budgetAlertsEnabled) private var budgetAlerts = true
    @AppStorage(SettingsKey.goalRemindersEnabled) private var goalReminders = true
    @AppStorage(SettingsKey.recoveryEncouragementEnabled) private var recoveryEncouragement = true

    @State private var isAuthorized = true

    private var reminderTime: Binding<Date> {
        Binding(
            get: { Calendar.rise.date(bySettingHour: dailyReminderMinutes / 60, minute: dailyReminderMinutes % 60, second: 0, of: .now) ?? .now },
            set: { date in
                let components = Calendar.rise.dateComponents([.hour, .minute], from: date)
                dailyReminderMinutes = (components.hour ?? 20) * 60 + (components.minute ?? 0)
            }
        )
    }

    var body: some View {
        Form {
            if !isAuthorized {
                Section {
                    Button("Autoriser les notifications") {
                        Task {
                            let granted = await NotificationService.requestAuthorization()
                            if !granted, let url = URL(string: UIApplication.openSettingsURLString) {
                                await UIApplication.shared.open(url)
                            }
                            await refresh()
                        }
                    }
                } footer: {
                    Text("Les notifications sont désactivées pour RISE dans les réglages de l'iPhone.")
                }
            }
            Section {
                Toggle("Rappel de saisie des dépenses", isOn: $dailyReminder)
                if dailyReminder {
                    DatePicker("Heure", selection: reminderTime, displayedComponents: .hourAndMinute)
                }
                Toggle("Bilan de la semaine (dimanche 18 h)", isOn: $weeklyReview)
                Toggle("Dépassement d'un budget", isOn: $budgetAlerts)
                Toggle("Rappel des objectifs (le 1er du mois)", isOn: $goalReminders)
                Toggle("Encouragements Recovery (19 h 30)", isOn: $recoveryEncouragement)
            } footer: {
                Text("L'alerte de dépense importante s'affiche directement dans RISE au moment de la saisie : règle-la dans Seuils d'alerte.")
            }
        }
        .navigationTitle("Rappels et notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: dailyReminder) { _, _ in update() }
        .onChange(of: dailyReminderMinutes) { _, _ in update() }
        .onChange(of: weeklyReview) { _, _ in update() }
        .onChange(of: goalReminders) { _, _ in update() }
        .onChange(of: recoveryEncouragement) { _, _ in update() }
    }

    private func refresh() async {
        isAuthorized = await NotificationService.isAuthorized()
    }

    private func update() {
        Task {
            if !(await NotificationService.isAuthorized()) {
                _ = await NotificationService.requestAuthorization()
            }
            await NotificationService.reschedule()
            await refresh()
        }
    }
}
