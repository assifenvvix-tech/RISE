import SwiftUI

/// Partage volontaire d'un bilan avec une personne de confiance.
/// Rien n'est envoyé automatiquement : l'utilisateur choisit l'app et le destinataire.
struct TrustedShareView: View {
    let snapshot: RecoverySnapshot
    let plan: RecoveryPlan?

    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.trustedContactName) private var contactName = ""
    @Environment(\.riseCurrency) private var currency

    private var reportText: String {
        RecoveryReportBuilder().text(snapshot: snapshot, plan: plan, userName: userName, currency: currency)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                Text(contactName.isEmpty
                     ? "Partager tes progrès avec une personne de confiance peut t'aider à tenir. Tu choisis à qui et quand."
                     : "Envoie ce bilan à \(contactName). Tu choisis l'application et le moment.")
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)

                RiseCard {
                    Text(reportText)
                        .font(.system(.footnote, design: .default))
                        .foregroundStyle(RiseColor.ink)
                        .textSelection(.enabled)
                }

                ShareLink(item: reportText, subject: Text("Bilan RISE"), message: Text("")) {
                    Label("Partager le bilan", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))

                Text("Le bilan ne contient que ton parcours Recovery : aucun solde, aucun compte, aucune autre dépense.")
                    .font(.caption)
                    .foregroundStyle(RiseColor.inkSecondary)
            }
            .padding(RiseSpacing.m)
        }
        .background(RiseColor.background)
        .navigationTitle("Partager un bilan")
        .navigationBarTitleDisplayMode(.inline)
    }
}
