import SwiftUI

/// Onglet Analyses. Les graphiques arrivent à l'étape 3.
struct AnalyticsTab: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Pas encore de données", systemImage: "chart.xyaxis.line")
            } description: {
                Text("Tes graphiques apparaîtront dès les premières opérations enregistrées.")
            }
            .background(RiseColor.background)
            .navigationTitle("Analyses")
        }
    }
}

#Preview { AnalyticsTab() }
