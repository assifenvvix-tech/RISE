import SwiftUI

/// Onglet Dépenses. L'historique, la saisie et les budgets par catégorie arrivent à l'étape 3.
struct ExpensesTab: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Aucune opération", systemImage: "list.bullet.rectangle")
            } description: {
                Text("Tes dépenses et revenus apparaîtront ici, classés par catégorie et par période.")
            }
            .background(RiseColor.background)
            .navigationTitle("Dépenses")
        }
    }
}

#Preview { ExpensesTab() }
