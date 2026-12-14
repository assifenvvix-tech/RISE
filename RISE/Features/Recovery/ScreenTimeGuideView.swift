import SwiftUI

/// Guide pour bloquer soi-même les sites et apps de paris avec Temps d'écran.
/// RISE ne peut pas les bloquer elle-même : l'API Temps d'écran demande une autorisation spéciale d'Apple.
struct ScreenTimeGuideView: View {
    private struct GuideStep: Identifiable {
        let id: Int
        let title: String
        let detail: String
    }

    private let websiteSteps = [
        GuideStep(id: 1, title: "Ouvre Réglages > Temps d'écran", detail: "Active Temps d'écran si ce n'est pas déjà fait."),
        GuideStep(id: 2, title: "Touche « Contenu et confidentialité »", detail: "Active l'interrupteur en haut de l'écran."),
        GuideStep(id: 3, title: "Contenu de l'App Store > Contenu web", detail: "Choisis « Limiter les sites web pour adultes »."),
        GuideStep(id: 4, title: "Sous « Ne jamais autoriser », ajoute les sites de paris", detail: "Un par un, les adresses des sites que tu utilises."),
    ]

    private let appSteps = [
        GuideStep(id: 1, title: "Réglages > Temps d'écran > Limites d'apps", detail: "Touche « Ajouter une limite »."),
        GuideStep(id: 2, title: "Sélectionne les apps de paris", detail: "Fixe une limite très courte, par exemple 1 minute par jour."),
        GuideStep(id: 3, title: "Confie le code à une personne de confiance", detail: "Dans Temps d'écran, « Utiliser un code » : demande-lui de le choisir."),
    ]

    var body: some View {
        List {
            Section {
                Text("Pour te protéger encore mieux, tu peux bloquer toi-même les sites et applications de paris avec les outils intégrés de l'iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .listRowBackground(Color.clear)
            }
            Section("Bloquer les sites de paris") {
                ForEach(websiteSteps) { stepRow($0) }
            }
            Section("Limiter les applications de paris") {
                ForEach(appSteps) { stepRow($0) }
            }
            Section {
                Button("Ouvrir les Réglages") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } footer: {
                Text("Pourquoi RISE ne bloque pas directement ? Apple réserve le blocage automatique à des applications ayant reçu une autorisation spéciale. Cette option pourra être étudiée dans une future version.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(RiseColor.background)
        .navigationTitle("Bloquer les paris")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepRow(_ step: GuideStep) -> some View {
        HStack(alignment: .top, spacing: RiseSpacing.s) {
            Text("\(step.id)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(RiseColor.onTint)
                .frame(width: 24, height: 24)
                .background(RiseColor.recovery, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title).font(.subheadline.weight(.semibold))
                Text(step.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}
