import SwiftData
import SwiftUI

@main
struct RISEApp: App {
    @AppStorage(SettingsKey.appearance) private var appearance: AppearancePreference = .system
    @AppStorage(SettingsKey.currencyCode) private var currencyCode: String = Currency.default.code

    private let container: ModelContainer?
    private let startupError: String?

    init() {
        // Avant la fin du lancement, pour gérer aussi un lancement par une notification.
        NotificationService.installForegroundPresenter()
        if LaunchOptions.isUITesting, let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
            UIView.setAnimationsEnabled(false)
        }
        do {
            container = LaunchOptions.isUITesting ? try ModelContainerFactory.makeInMemory() : try ModelContainerFactory.makePersistent()
            startupError = nil
        } catch {
            container = nil
            startupError = error.localizedDescription
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    RootView()
                        .modelContainer(container)
                } else {
                    StorageErrorView(message: startupError ?? "")
                }
            }
            .environment(\.riseCurrency, Currency.with(code: currencyCode))
            .preferredColorScheme(appearance.colorScheme)
            .tint(RiseColor.accent)
        }
    }
}

/// Affiché si la base locale ne peut pas être ouverte (cas exceptionnel).
struct StorageErrorView: View {
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Impossible d'ouvrir tes données", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Redémarre l'application. Si le problème persiste, restaure une sauvegarde depuis l'export.\n\n\(message)")
        }
    }
}
