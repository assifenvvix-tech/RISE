import SwiftUI

/// Onglet Objectifs. Objectifs d'épargne et provisions arrivent à l'étape 3.
struct GoalsTab: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Aucun objectif", systemImage: "target")
            } description: {
                Text("Crée des objectifs d'épargne et des provisions pour tes dépenses futures, comme le loyer.")
            }
            .background(RiseColor.background)
            .navigationTitle("Objectifs")
        }
    }
}

#Preview { GoalsTab() }
