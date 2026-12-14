import SwiftUI

/// Confidentialité : verrouillage Face ID et masquage dans le sélecteur d'apps.
struct PrivacySettingsView: View {
    @AppStorage(SettingsKey.biometricLockEnabled) private var lockEnabled = false
    @AppStorage(SettingsKey.hideInAppSwitcher) private var hideInSwitcher = true

    private var biometry: String { AppLockService.biometryName }

    var body: some View {
        Form {
            Section {
                Toggle("Verrouiller avec \(biometry)", isOn: Binding(
                    get: { lockEnabled },
                    set: { newValue in
                        if newValue {
                            Task { if await AppLockService.confirmOwner() { lockEnabled = true } }
                        } else {
                            lockEnabled = false
                        }
                    }
                ))
                .disabled(!AppLockService.canAuthenticate && !lockEnabled)
                Toggle("Masquer le contenu dans le sélecteur d'apps", isOn: $hideInSwitcher)
            } footer: {
                Text(AppLockService.canAuthenticate
                     ? "RISE se verrouille dès que tu quittes l'app. Si \(biometry) échoue, le code de l'iPhone est demandé."
                     : "Active un code sur ton iPhone pour pouvoir verrouiller RISE.")
            }
            Section("Tes données") {
                Label("Stockées uniquement sur cet iPhone, chiffrées par iOS", systemImage: "lock.iphone")
                Label("Aucun serveur, aucun compte, aucune publicité", systemImage: "icloud.slash")
                Label("Jamais de mot de passe bancaire ou Mobile Money", systemImage: "creditcard.trianglebadge.exclamationmark")
                Label("Incluses dans la sauvegarde iCloud ou ordinateur de l'iPhone", systemImage: "externaldrive")
            }
            .font(.subheadline)
        }
        .navigationTitle("Confidentialité")
        .navigationBarTitleDisplayMode(.inline)
    }
}
