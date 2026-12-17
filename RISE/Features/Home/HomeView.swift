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
                    HomeView(snapshot: .preview, onAddEntry: {}, onOpen: router.open, onSpendingUrge: {})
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
    @Query private var spendingUrges: [SpendingUrge]
    @AppStorage(SettingsKey.payday) private var payday = 0
    @AppStorage(SettingsKey.paydayCardHandled) private var paydayHandled = ""

    @State private var isAddingEntry = false
    @State private var isTellingDream = false
    @State private var isTalkingSpending = false
    @State private var isChoosingUrge = false
    @State private var urgePlan: RecoveryPlan?
    @State private var waitingToDecide: SpendingUrge?

    /// Bilan du soir, à partir de 19 heures (calculé par RISE).
    private var nightly: NightlySummary? {
        let hour = Calendar.rise.component(.hour, from: .now)
        guard hour >= 19 || hour < 3, !entries.isEmpty || !urges.isEmpty || !spendingUrges.isEmpty else { return nil }
        let builder = SnapshotBuilder()
        let streak = plans.first.map { builder.recovery(entries: entries, urges: urges, plan: $0).summary.daysWithoutBet } ?? 0
        return builder.nightly(entries: entries, urges: urges, spendingUrges: spendingUrges, streakDays: streak)
    }

    var body: some View {
        HomeView(
            snapshot: SnapshotBuilder().home(
                userName: userName, entries: entries, budgetLines: budgetLines,
                provisions: provisions, goals: goals, urges: urges, plan: plans.first, spendingUrges: spendingUrges,
                payday: payday, paydayHandled: paydayHandled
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
            // Sans habitude suivie, l'envie est une envie de dépenser : on va droit à la discussion.
            onSpendingUrge: { if plans.isEmpty { isTalkingSpending = true } else { isChoosingUrge = true } },
            onDecideWaiting: { id in waitingToDecide = spendingUrges.first { $0.uuid == id } },
            onPaydayPutAside: { item, amount in
                if let goal = goals.first(where: { $0.isLifeGoal && !$0.isArchived }) {
                    modelContext.insert(LedgerEntry(amount: amount, kind: .savingDeposit, title: "Jour de paie : mon rêve d'abord", goal: goal))
                    try? modelContext.save()
                    Haptics.success()
                }
                paydayHandled = Payday.key(for: item.date)
            },
            onPaydayLater: { item in paydayHandled = Payday.key(for: item.date) },
            showsSetupPrompt: !setupPromptDone && !entries.isEmpty,
            nightly: nightly
        )
        .sheet(isPresented: $isAddingEntry) {
            EntryEditorView(entry: nil)
        }
        .fullScreenCover(isPresented: $isTellingDream) {
            AssistantOnboardingView(mode: .dreamOnly)
        }
        .sheet(isPresented: $isTalkingSpending) {
            SpendingUrgeView()
        }
        .confirmationDialog("L'envie me prend…", isPresented: $isChoosingUrge, titleVisibility: .visible) {
            Button("…de dépenser") { isTalkingSpending = true }
            ForEach(plans) { plan in
                Button(plan.addiction == .other ? "…de craquer (\(plan.displayName))" : "…" + plan.addiction.urgeChoice.dropFirst("L'envie me prend ".count)) { urgePlan = plan }
            }
        }
        .fullScreenCover(item: $urgePlan) { plan in
            UrgeFlowView(plan: plan)
        }
        .sheet(item: $waitingToDecide) { urge in
            SpendingUrgeView(existing: urge)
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
    /// Ouvre « L'envie me prend » : la discussion sur une dépense, ou le mode SOS d'une habitude.
    var onSpendingUrge: (() -> Void)? = nil
    /// Ouvre une envie mise en attente pour la trancher.
    var onDecideWaiting: (UUID) -> Void = { _ in }
    /// Jour de paie : verse la somme proposée sur le rêve.
    var onPaydayPutAside: ((PaydayItem, Int64) -> Void)? = nil
    var onPaydayLater: (PaydayItem) -> Void = { _ in }
    /// Rappels et Face ID sont proposés ici, après la première opération, plutôt qu'au premier lancement.
    var showsSetupPrompt = false
    /// Bilan du soir (à partir de 19 heures).
    var nightly: NightlySummary? = nil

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

                if let payday = snapshot.payday {
                    PaydayCard(
                        item: payday, name: snapshot.userName, tone: AssistantTone.current,
                        onPutAside: putAsideAction(for: payday),
                        onLater: { onPaydayLater(payday) }
                    )
                }

                spendingButtons

                if let nightly {
                    NightlySummaryCard(summary: nightly, name: snapshot.userName, tone: AssistantTone.current)
                }

                ForEach(snapshot.waitingUrges) { item in
                    Button { onDecideWaiting(item.id) } label: { WaitingUrgeCard(item: item) }
                        .buttonStyle(.plain)
                }

                if !snapshot.victories.isEmpty {
                    VictoriesCard(summary: snapshot.victories)
                }

                ForEach(snapshot.pendingProvisions) { item in
                    PendingProvisionBanner(item: item) { onConfirmProvision(item) }
                }

                tappable("Voir les budgets par catégorie", .budgets) {
                    BudgetSummaryCard(snapshot: snapshot)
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

    private func putAsideAction(for item: PaydayItem) -> ((Int64) -> Void)? {
        guard let onPaydayPutAside else { return nil }
        return { amount in onPaydayPutAside(item, amount) }
    }

    /// Le cœur de RISE : parler d'une envie avant de dépenser. La saisie directe reste à côté.
    @ViewBuilder
    private var spendingButtons: some View {
        if onSpendingUrge != nil || onAddEntry != nil {
            HStack(spacing: RiseSpacing.s) {
                if let onSpendingUrge {
                    Button(action: onSpendingUrge) {
                        Label("L'envie me prend", systemImage: "hand.raised.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.risePrimary)
                }
                if let onAddEntry {
                    Button(action: onAddEntry) {
                        Label("Dépense", systemImage: "plus")
                    }
                    .buttonStyle(.riseSecondary)
                    .frame(maxWidth: 130)
                    .accessibilityLabel("Ajouter une dépense")
                }
            }
        }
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
