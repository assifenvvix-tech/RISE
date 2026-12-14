import SwiftData
import SwiftUI

/// Racine de l'interface : prépare les données initiales, puis affiche les onglets.
/// L'onboarding et le verrou Face ID s'y ajoutent plus loin dans l'étape 3.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        MainTabView()
            .task {
                do {
                    try SeedDataService.seedCategoriesIfNeeded(in: modelContext)
                    try ProvisionActions.applyAutomaticDeposits(in: modelContext)
                } catch {
                    assertionFailure("Seed failed: \(error)")
                }
            }
    }
}

#Preview {
    RootView()
        .modelContainer(try! ModelContainerFactory.makeInMemory())
}
