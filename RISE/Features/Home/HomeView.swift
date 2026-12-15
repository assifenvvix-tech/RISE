import SwiftData
import SwiftUI

/// Onglet Accueil : pile de navigation, bouton Paramètres et ajout rapide.
struct HomeTab: View {
    @Binding var isShowingSettings: Bool
    let router = AppRouter.shared

    init(isShowingSettings: Binding<Bool>) {
        _isShowingSettings = isShowingSettings
    }

    var body: some View {
        NavigationStack {
            Group {
                if LaunchOptions.useDemoData {
                    HomeView(snapshot: .preview, onOpen: router.open)
                } else {
                    HomeScreen(onOpen: router.open)
                }
            }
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

/// Accueil branché sur les données.
private struct HomeScreen: View {
    let onOpen: (AppRoute) -> Void

    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKey.userName) private var userName = ""

    @Query private var entries: [LedgerEntry]
    @Query private var budgetLines: [BudgetLine]
    @Query private var provisions: [Provision]
    @Query private var goals: [SavingsGoal]
    @Query private var urges: [UrgeLog]
    @Query(sort: \RecoveryPlan.startDate) private var plans: [RecoveryPlan]

    @State private var isAddingEntry = false

    var body: some View {
        HomeView(
            snapshot: SnapshotBuilder().home(
                userName: userName, entries: entries, budgetLines: budgetLines,
                provisions: provisions, goals: goals, urges: urges, plan: plans.first
            ),
            onConfirmProvision: { item in
                guard let provision = provisions.first(where: { $0.uuid == item.id }) else { return }
                ProvisionActions.deposit(provision, in: modelContext)
                try? modelContext.save()
                Haptics.success()
            },
            onAddEntry: { isAddingEntry = true },
            onOpen: onOpen
        )
        .sheet(isPresented: $isAddingEntry) {
            EntryEditorView(entry: nil)
        }
    }
}

/// Tableau de bord : situation du mois en un coup d'œil.
struct HomeView: View {
    let snapshot: HomeSnapshot
    var onConfirmProvision: (PendingProvisionItem) -> Void = { _ in }
    var onAddEntry: (() -> Void)? = nil
    var onOpen: (AppRoute) -> Void = { _ in }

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

                tappable("Voir les budgets par catégorie", .budgets) {
                    BudgetSummaryCard(snapshot: snapshot)
                }

                HStack(spacing: RiseSpacing.s) {
                    tappable("Voir les objectifs", .goals) { StatTile(
                        title: "Épargne constituée",
                        systemImage: "banknote",
                        amount: snapshot.savingsTotal,
                        detail: snapshot.savingsThisMonth == 0
                            ? "Rien ce mois-ci"
                            : "\(MoneyFormatter.compact(snapshot.savingsThisMonth, currency: currency)) ce mois"
                    ) }
                    tappable("Voir les provisions", .goals) { StatTile(
                        title: "Provisions",
                        systemImage: "calendar.badge.clock",
                        amount: snapshot.provisionsTotal,
                        tint: RiseColor.gold,
                        detail: snapshot.provisionsTotal < 0 ? "À reconstituer" : "Réservé"
                    ) }
                }

                if let recovery = snapshot.recovery {
                    tappable("Ouvrir Recovery", .recovery) {
                        RecoveryIndicatorCard(summary: recovery)
                    }
                }

                tappable("Voir les objectifs", .goals) {
                    GoalsPreviewCard(goals: snapshot.goals)
                }
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle(greeting)
        .safeAreaInset(edge: .bottom) {
            if let onAddEntry {
                Button(action: onAddEntry) {
                    Label("Ajouter une opération", systemImage: "plus")
                }
                .buttonStyle(.risePrimary)
                .padding(.horizontal, RiseSpacing.m)
                .padding(.bottom, RiseSpacing.xs)
            }
        }
    }
}

extension HomeView {
    /// Rend une carte de l'accueil touchable : elle ouvre l'onglet correspondant.
    func tappable<Content: View>(_ hint: String, _ route: AppRoute, @ViewBuilder content: () -> Content) -> some View {
        Button { onOpen(route) } label: { content() }
            .buttonStyle(.plain)
            .accessibilityHint(hint)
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
