import SwiftData
import SwiftUI

/// Racine de l'interface : onboarding au premier lancement, verrou Face ID,
/// masquage dans le sélecteur d'apps, puis les onglets.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.onboardingCompleted) private var onboardingCompleted = false
    @AppStorage(SettingsKey.hideInAppSwitcher) private var hideInSwitcher = true

    @State private var lock = AppLockService()

    var body: some View {
        ZStack {
            if onboardingCompleted {
                MainTabView()
                    .task {
                        do {
                            try SeedDataService.seedCategoriesIfNeeded(in: modelContext)
                            try ProvisionActions.applyAutomaticDeposits(in: modelContext)
                            try RecoveryActions.normalize(in: modelContext)
                            try RecoveryActions.reassessLevels(in: modelContext)
                        } catch {
                            assertionFailure("Seed failed: \(error)")
                        }
                        await NotificationService.reschedule()
                        applyScreenTimeRules()
                    }
            } else {
                AssistantOnboardingView()
            }

            if lock.isLocked && onboardingCompleted {
                LockScreenView(lock: lock)
                    .transition(.opacity)
            } else if hideInSwitcher && scenePhase != .active {
                PrivacyCoverView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: lock.isLocked)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: lock.lockIfEnabled()
            case .active:
                if lock.isLocked { Task { await lock.unlock() } }
                if onboardingCompleted { applyScreenTimeRules() }
            default: break
            }
        }
        .task {
            if lock.isLocked { await lock.unlock() }
        }
    }

    /// Temps d'écran : lève un blocage terminé, et bloque le jour de paie si la personne l'a choisi.
    private func applyScreenTimeRules() {
        let blocker = ScreenTimeBlocker.shared
        blocker.unblockIfExpired()
        let day = UserDefaults.standard.integer(forKey: SettingsKey.payday)
        if let payday = Payday.date(day: day, inMonthOf: .now) {
            blocker.blockForPaydayIfNeeded(isPayday: Calendar.rise.isDateInToday(payday))
        }
    }
}

/// Écran affiché tant que l'app est verrouillée.
struct LockScreenView: View {
    let lock: AppLockService

    var body: some View {
        VStack(spacing: RiseSpacing.l) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(RiseColor.accent)
            Text("RISE est verrouillé")
                .font(.title2.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            if let error = lock.lastError {
                Text(error).font(.footnote).foregroundStyle(RiseColor.critical)
            }
            Spacer()
            Button("Déverrouiller avec \(AppLockService.biometryName)") {
                Task { await lock.unlock() }
            }
            .buttonStyle(.risePrimary)
            .disabled(lock.isAuthenticating)
            .padding(RiseSpacing.l)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RiseColor.background.ignoresSafeArea())
    }
}

/// Cache le contenu quand l'app passe en arrière-plan (sélecteur d'apps).
struct PrivacyCoverView: View {
    var body: some View {
        ZStack {
            RiseColor.background.ignoresSafeArea()
            Text("RISE")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(RiseColor.accent)
        }
    }
}

#Preview {
    RootView()
        .modelContainer(try! ModelContainerFactory.makeInMemory())
}
