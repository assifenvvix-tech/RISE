import SwiftUI

/// Onglet Accueil : pile de navigation + bouton Paramètres.
/// À l'étape 3, l'instantané sera calculé à partir des données SwiftData.
struct HomeTab: View {
    @Binding var isShowingSettings: Bool
    @AppStorage("userName") private var userName = ""

    var body: some View {
        NavigationStack {
            HomeView(snapshot: LaunchOptions.useDemoData ? .preview : .empty(userName: userName))
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isShowingSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Paramètres")
                    }
                }
        }
    }
}

/// Tableau de bord : situation du mois en un coup d'œil.
struct HomeView: View {
    let snapshot: HomeSnapshot
    var onConfirmProvision: (PendingProvisionItem) -> Void = { _ in }

    @Environment(\.riseCurrency) private var currency

    private var greeting: String {
        let hour = Calendar.rise.component(.hour, from: .now)
        let base = switch hour {
        case 5..<12: "Bonjour"
        case 12..<18: "Bon après-midi"
        default: "Bonsoir"
        }
        return snapshot.userName.isEmpty ? base : "\(base), \(snapshot.userName)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                ForEach(snapshot.pendingProvisions) { item in
                    PendingProvisionBanner(item: item) { onConfirmProvision(item) }
                }

                BudgetSummaryCard(snapshot: snapshot)

                HStack(spacing: RiseSpacing.s) {
                    StatTile(
                        title: "Épargne constituée",
                        systemImage: "banknote",
                        amount: snapshot.savingsTotal,
                        detail: snapshot.savingsThisMonth == 0
                            ? "Rien ce mois-ci"
                            : "\(MoneyFormatter.compact(snapshot.savingsThisMonth, currency: currency)) ce mois"
                    )
                    StatTile(
                        title: "Provisions",
                        systemImage: "calendar.badge.clock",
                        amount: snapshot.provisionsTotal,
                        tint: RiseColor.gold,
                        detail: snapshot.provisionsTotal < 0 ? "À reconstituer" : "Réservé"
                    )
                }

                if let recovery = snapshot.recovery {
                    RecoveryIndicatorCard(summary: recovery)
                }

                GoalsPreviewCard(goals: snapshot.goals)
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle(greeting)
    }
}

#Preview("Avec données") {
    NavigationStack {
        HomeView(snapshot: .preview)
    }
}

#Preview("Vide") {
    NavigationStack {
        HomeView(snapshot: .empty())
    }
}
