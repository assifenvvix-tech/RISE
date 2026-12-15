import SwiftUI

/// Carte de l'accueil qui propose, une fois l'app prise en main, les rappels et le verrouillage Face ID.
/// Elle disparaît dès que l'on touche « Plus tard » ou que tout est activé.
struct SetupPromptCard: View {
    @AppStorage(SettingsKey.setupPromptDone) private var isDone = false
    @AppStorage(SettingsKey.dailyReminderEnabled) private var dailyReminder = false
    @AppStorage(SettingsKey.biometricLockEnabled) private var lockEnabled = false

    @State private var remindersRefused = false

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Deux réglages utiles")
                    .font(.riseCardTitle)
                    .foregroundStyle(RiseColor.ink)

                row(
                    title: "Rappel du soir",
                    detail: remindersRefused
                        ? "Autorise les notifications de RISE dans Réglages iOS pour recevoir les rappels."
                        : "Un petit rappel pour noter tes dépenses, et un bilan le dimanche.",
                    isOn: dailyReminder,
                    action: "Activer les rappels",
                    perform: enableReminders
                )

                if AppLockService.canAuthenticate {
                    row(
                        title: "Verrouiller avec \(AppLockService.biometryName)",
                        detail: "Personne d'autre ne voit tes finances.",
                        isOn: lockEnabled,
                        action: "Activer \(AppLockService.biometryName)",
                        perform: enableLock
                    )
                }

                Button(allDone ? "Terminé" : "Plus tard") { isDone = true }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .tint(RiseColor.accent)
            }
        }
    }

    private var allDone: Bool {
        dailyReminder && (lockEnabled || !AppLockService.canAuthenticate)
    }

    private func row(title: String, detail: String, isOn: Bool, action: String, perform: @escaping () async -> Void) -> some View {
        HStack(alignment: .center, spacing: RiseSpacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
                Text(detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
            Spacer(minLength: RiseSpacing.xs)
            if isOn {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(RiseColor.positive)
                    .accessibilityLabel("Activé")
            } else {
                Button("Activer") { Task { await perform() } }
                    .buttonStyle(.borderedProminent)
                    .tint(RiseColor.accent)
                    .accessibilityLabel(action)
            }
        }
    }

    private func enableReminders() async {
        let granted = await NotificationService.requestAuthorization()
        guard granted else {
            remindersRefused = true
            return
        }
        dailyReminder = true
        await NotificationService.reschedule()
        Haptics.success()
    }

    private func enableLock() async {
        if await AppLockService.confirmOwner() {
            lockEnabled = true
            Haptics.success()
        }
    }
}
