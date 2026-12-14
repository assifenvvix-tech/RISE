import SwiftUI

/// Onglet Recovery. Le parcours complet (envies, progression, partage) arrive à l'étape 3.
struct RecoveryTab: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Ton parcours commence ici", systemImage: "arrow.up.heart")
            } description: {
                Text("Suis tes jours sans pari, note tes envies et mesure l'argent que tu gardes pour toi.")
            }
            .background(RiseColor.background)
            .navigationTitle("Recovery")
        }
    }
}

#Preview { RecoveryTab() }
