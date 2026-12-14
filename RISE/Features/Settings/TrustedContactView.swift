import SwiftUI

/// Personne de confiance : simple contact à qui l'utilisateur peut envoyer un bilan.
/// Aucun accès automatique, aucune surveillance.
struct TrustedContactView: View {
    @AppStorage(SettingsKey.trustedContactName) private var name = ""
    @AppStorage(SettingsKey.trustedContactDetail) private var detail = ""

    var body: some View {
        Form {
            Section {
                TextField("Prénom", text: $name)
                    .textContentType(.name)
                TextField("Téléphone ou e-mail (facultatif)", text: $detail)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
            } footer: {
                Text("Tu restes maître du partage : RISE ne contacte jamais cette personne d'elle-même. Depuis Recovery > Partager un bilan, tu choisis quand lui envoyer un résumé.")
            }
        }
        .navigationTitle("Personne de confiance")
        .navigationBarTitleDisplayMode(.inline)
    }
}
