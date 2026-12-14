import SwiftData
import SwiftUI

/// Onglet Objectifs : objectifs d'épargne et provisions, branchés sur SwiftData.
struct GoalsTab: View {
    var body: some View {
        NavigationStack {
            if LaunchOptions.useDemoData {
                GoalsView(snapshot: DemoData.goals)
            } else {
                GoalsScreen()
            }
        }
    }
}

private struct GoalsScreen: View {
    @Query private var goals: [SavingsGoal]
    @Query private var provisions: [Provision]

    @State private var selectedGoal: SavingsGoal?
    @State private var selectedProvision: Provision?
    @State private var isCreatingGoal = false
    @State private var isCreatingProvision = false

    var body: some View {
        GoalsView(
            snapshot: SnapshotBuilder().goals(goals: goals, provisions: provisions),
            onSelectGoal: { id in selectedGoal = goals.first { $0.uuid == id } },
            onSelectProvision: { id in selectedProvision = provisions.first { $0.uuid == id } },
            onAddGoal: { isCreatingGoal = true },
            onAddProvision: { isCreatingProvision = true }
        )
        .navigationDestination(item: $selectedGoal) { GoalDetailView(goal: $0) }
        .navigationDestination(item: $selectedProvision) { ProvisionDetailView(provision: $0) }
        .sheet(isPresented: $isCreatingGoal) { GoalEditorView(goal: nil) }
        .sheet(isPresented: $isCreatingProvision) { ProvisionEditorView(provision: nil) }
    }
}

/// Objectifs d'épargne et provisions.
struct GoalsView: View {
    let snapshot: GoalsSnapshot
    var onSelectGoal: (UUID) -> Void = { _ in }
    var onSelectProvision: (UUID) -> Void = { _ in }
    var onAddGoal: (() -> Void)? = nil
    var onAddProvision: (() -> Void)? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                RiseCard(padding: RiseSpacing.l) {
                    VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                        Text("Épargne dans tes objectifs")
                            .font(.riseLabel)
                            .foregroundStyle(RiseColor.inkSecondary)
                        AmountText(minorUnits: snapshot.totalSaved, font: .riseHero)
                    }
                }

                SectionHeader(title: "Objectifs")
                if snapshot.goals.isEmpty {
                    emptyCard("Crée un objectif : épargne de sécurité, voyage, voiture, logement…", systemImage: "target")
                } else {
                    ForEach(snapshot.goals) { goal in
                        Button { onSelectGoal(goal.id) } label: { GoalCard(goal: goal) }
                            .buttonStyle(.plain)
                    }
                }

                SectionHeader(title: "Provisions")
                if snapshot.provisions.isEmpty {
                    emptyCard("Lisse une dépense future, comme le loyer annuel, en la mettant de côté chaque mois.", systemImage: "calendar.badge.clock")
                } else {
                    ForEach(snapshot.provisions) { provision in
                        Button { onSelectProvision(provision.id) } label: { ProvisionCard(provision: provision) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle("Objectifs")
        .toolbar {
            if onAddGoal != nil || onAddProvision != nil {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let onAddGoal {
                            Button("Nouvel objectif", systemImage: "target", action: onAddGoal)
                        }
                        if let onAddProvision {
                            Button("Nouvelle provision", systemImage: "calendar.badge.clock", action: onAddProvision)
                        }
                    } label: {
                        Image(systemName: "plus").font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Ajouter")
                }
            }
        }
    }

    private func emptyCard(_ text: String, systemImage: String) -> some View {
        RiseCard {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: systemImage)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }
}

/// Carte d'un objectif : anneau de progression, montants, date et effort mensuel.
struct GoalCard: View {
    let goal: GoalItem

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            HStack(spacing: RiseSpacing.m) {
                ProgressRing(progress: goal.progress, tint: goal.color.color, lineWidth: 6) {
                    Image(systemName: goal.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(goal.color.color)
                }
                .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(goal.name)
                            .font(.headline)
                            .foregroundStyle(RiseColor.ink)
                        Spacer()
                        Text("\(Int((goal.progress * 100).rounded())) %")
                            .font(.riseAmountSmall)
                            .foregroundStyle(RiseColor.ink)
                    }
                    Text("\(MoneyFormatter.string(goal.saved, currency: currency)) sur \(MoneyFormatter.string(goal.target, currency: currency))")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                    if let date = goal.targetDate {
                        Text(detailLine(date: date))
                            .font(.caption)
                            .foregroundStyle(goal.color.color)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func detailLine(date: Date) -> String {
        let when = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR")))
        if let monthly = goal.monthlyNeeded() {
            return "\(MoneyFormatter.string(monthly, currency: currency)) par mois jusqu'à \(when)"
        }
        return "Objectif atteint"
    }
}

/// Carte d'une provision : réserve, mensualité, échéance.
struct ProvisionCard: View {
    let provision: ProvisionItem

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(spacing: RiseSpacing.s) {
                    CategoryIcon(systemImage: provision.systemImage, tint: RiseColor.gold)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provision.name)
                            .font(.headline)
                            .foregroundStyle(RiseColor.ink)
                        Text("\(MoneyFormatter.string(provision.monthlyAmount, currency: currency)) par mois")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        AmountText(minorUnits: provision.reserve, font: .riseAmountSmall, color: provision.reserve < 0 ? RiseColor.warning : RiseColor.ink)
                        Text(provision.reserve < 0 ? "à reconstituer" : "en réserve")
                            .font(.caption2)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                RiseProgressBar(value: provision.progress, tint: RiseColor.gold, height: 6)
                if let due = provision.dueDate {
                    Text("Prochaine échéance : \(due.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))) · \(MoneyFormatter.string(provision.totalAmount, currency: currency))")
                        .font(.caption)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { GoalsView(snapshot: DemoData.goals) }
}
