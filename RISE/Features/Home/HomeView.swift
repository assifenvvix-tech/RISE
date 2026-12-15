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
    @AppStorage(SettingsKey.setupPromptDone) private var setupPromptDone = false

    @State private var isAddingEntry = false
    @State private var isTellingDream = false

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
            onOpen: onOpen,
            onTellDream: { isTellingDream = true },
            showsSetupPrompt: !setupPromptDone && !entries.isEmpty
        )
        .sheet(isPresented: $isAddingEntry) {
            EntryEditorView(entry: nil)
        }
        .fullScreenCover(isPresented: $isTellingDream) {
            AssistantOnboardingView(mode: .dreamOnly)
        }
    }
}

/// Tableau de bord : situation du mois en un coup d'œil.
struct HomeView: View {
    let snapshot: HomeSnapshot
    var onConfirmProvision: (PendingProvisionItem) -> Void = { _ in }
    var onAddEntry: (() -> Void)? = nil
    var onOpen: (AppRoute) -> Void = { _ in }
    /// Ouvre la conversation avec RISE pour confier son rêve (personnes inscrites avant la 1.3).
    var onTellDream: (() -> Void)? = nil
    /// Rappels et Face ID sont proposés ici, après la première opération, plutôt qu'au premier lancement.
    var showsSetupPrompt = false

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
                if let lifeGoal = snapshot.lifeGoal {
                    tappable("Voir les objectifs", .goals) {
                        LifeGoalCard(item: lifeGoal, line: AssistantVoice.homeLine(progress: lifeGoal.progress, tone: AssistantTone.current))
                    }
                } else if let onTellDream {
                    Button(action: onTellDream) { DreamInvitationCard() }
                        .buttonStyle(.plain)
                }

                ForEach(snapshot.pendingProvisions) { item in
                    PendingProvisionBanner(item: item) { onConfirmProvision(item) }
                }

                tappable("Voir les budgets par catégorie", .budgets) {
                    BudgetSummaryCard(snapshot: snapshot)
                }

                if let onAddEntry {
                    Button(action: onAddEntry) {
                        Label("Dépense", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.risePrimary)
                    .accessibilityLabel("Ajouter une dépense")
                }

                if showsSetupPrompt {
                    SetupPromptCard()
                }

                recentSection

                tappable("Voir les objectifs", .goals) {
                    GoalsPreviewCard(goals: snapshot.goals)
                }
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle(greeting)
    }

    /// Les cinq dernières opérations, pour vérifier d'un coup d'œil ce qui a été noté.
    private var recentSection: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(
                title: "Dernières opérations",
                actionTitle: snapshot.recentEntries.isEmpty ? nil : "Tout voir",
                action: { onOpen(.expenses) }
            )
            RiseCard {
                if snapshot.recentEntries.isEmpty {
                    HStack(spacing: RiseSpacing.s) {
                        CategoryIcon(systemImage: "list.bullet.rectangle")
                        Text("Note ta première dépense : elle apparaîtra ici.")
                            .font(.subheadline)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                } else {
                    VStack(spacing: RiseSpacing.s) {
                        ForEach(snapshot.recentEntries) { item in
                            EntryRow(entry: item)
                        }
                    }
                }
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
