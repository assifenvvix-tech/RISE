import SwiftData
import SwiftUI

/// Outils du parcours Recovery.
enum RecoveryTool: String, Identifiable, Hashable {
    case history, vulnerability, plan, share, block

    var id: Self { self }
}

/// Onglet Recovery, branché sur SwiftData.
struct RecoveryTab: View {
    var body: some View {
        NavigationStack {
            if LaunchOptions.useDemoData {
                RecoveryView(snapshot: DemoData.recovery, hasPlan: true)
            } else {
                RecoveryScreen()
            }
        }
    }
}

private struct RecoveryScreen: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \UrgeLog.date, order: .reverse) private var urges: [UrgeLog]
    @Query private var plans: [RecoveryPlan]
    @Query(filter: #Predicate<BudgetCategory> { $0.roleRaw == "betting" }) private var bettingCategories: [BudgetCategory]

    @State private var isUrgeFlowPresented = false
    @State private var isLoggingBet = false
    @State private var tool: RecoveryTool?
    @State private var isEditingPlan = false
    private var router = AppRouter.shared

    var body: some View {
        RecoveryView(
            snapshot: SnapshotBuilder().recovery(entries: entries, urges: urges, plan: plans.first),
            hasPlan: !plans.isEmpty,
            onUrge: { isUrgeFlowPresented = true },
            onLogBet: { isLoggingBet = true },
            onTool: { selected in
                if selected == .plan { isEditingPlan = true } else { tool = selected }
            }
        )
        .onChange(of: router.pending, initial: true) { _, _ in
            if router.consume(.urge) { isUrgeFlowPresented = true }
        }
        .fullScreenCover(isPresented: $isUrgeFlowPresented) {
            UrgeFlowView(plan: plans.first, bettingCategory: bettingCategories.first)
        }
        .sheet(isPresented: $isLoggingBet) {
            EntryEditorView(entry: nil, initialKind: .expense, initialCategory: bettingCategories.first)
        }
        .sheet(isPresented: $isEditingPlan) {
            RecoveryPlanEditor(plan: plans.first)
        }
        .navigationDestination(item: $tool) { tool in
            switch tool {
            case .history:
                RecoveryHistoryView(events: SnapshotBuilder().recovery(entries: entries, urges: urges, plan: plans.first).events)
            case .vulnerability:
                VulnerabilityView(bets: SnapshotBuilder().bets(from: entries), urges: urges.map(\.value))
            case .share:
                TrustedShareView(snapshot: SnapshotBuilder().recovery(entries: entries, urges: urges, plan: plans.first), plan: plans.first)
            case .block:
                ScreenTimeGuideView()
            case .plan:
                EmptyView()
            }
        }
    }
}

/// Tableau de bord du parcours de réduction des paris.
struct RecoveryView: View {
    let snapshot: RecoverySnapshot
    var hasPlan: Bool = true
    var onUrge: () -> Void = {}
    var onLogBet: () -> Void = {}
    var onTool: (RecoveryTool) -> Void = { _ in }

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                if !hasPlan {
                    planInvitation
                }
                streakCard

                Button(action: onUrge) {
                    Label("J'ai envie de parier", systemImage: "hand.raised.fill")
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .accessibilityHint("Ouvre une pause guidée pour traverser l'envie")

                LazyVGrid(columns: [GridItem(.flexible(), spacing: RiseSpacing.s), GridItem(.flexible())], spacing: RiseSpacing.s) {
                    metricTile(title: "Envies surmontées", value: "\(snapshot.summary.urgesOvercome) sur \(snapshot.urgesTotal)", systemImage: "hand.raised")
                    metricTile(title: "Argent gardé", value: MoneyFormatter.string(snapshot.summary.avoidedAmount, currency: currency), systemImage: "leaf")
                    metricTile(title: "Mises ce mois", value: MoneyFormatter.string(snapshot.summary.betSpendingThisMonth, currency: currency), systemImage: "sportscourt")
                    metricTile(title: "Plus longue série", value: "\(snapshot.longestStreak) jours", systemImage: "flame")
                }

                if let limit = snapshot.weeklyLimit {
                    weeklyLimitCard(limit: limit)
                }

                journal
                tools
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle("Recovery")
    }

    private var streakCard: some View {
        RiseCard(padding: RiseSpacing.l) {
            HStack(spacing: RiseSpacing.l) {
                ProgressRing(progress: snapshot.summary.milestoneProgress, tint: RiseColor.recovery, lineWidth: 10) {
                    VStack(spacing: 0) {
                        Text("\(snapshot.summary.daysWithoutBet)")
                            .font(.riseHero)
                            .foregroundStyle(RiseColor.ink)
                        Text(snapshot.summary.daysWithoutBet > 1 ? "jours" : "jour")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                    Text("Sans pari")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("Prochain palier : \(snapshot.summary.nextMilestone) jours")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(RiseColor.recovery)
                    Text(snapshot.encouragement)
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func metricTile(title: String, value: String, systemImage: String) -> some View {
        RiseCard(padding: RiseSpacing.s + 2) {
            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(RiseColor.recovery)
                Text(title)
                    .font(.riseLabel)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.riseAmountSmall)
                    .foregroundStyle(RiseColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func weeklyLimitCard(limit: Int64) -> some View {
        let ratio = limit > 0 ? Double(snapshot.betSpendingThisWeek) / Double(limit) : 0
        return RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                HStack {
                    Text("Limite de la semaine")
                        .font(.riseCardTitle)
                        .foregroundStyle(RiseColor.ink)
                    Spacer()
                    Text("\(MoneyFormatter.string(snapshot.betSpendingThisWeek, currency: currency)) / \(MoneyFormatter.string(limit, currency: currency))")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                }
                RiseProgressBar(value: ratio, tint: ratio >= 1 ? RiseColor.warning : RiseColor.recovery, height: 6)
            }
        }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Journal", actionTitle: snapshot.events.count > 4 ? "Tout voir" : nil, action: { onTool(.history) })
            RiseCard {
                if snapshot.events.isEmpty {
                    Text("Tes envies surmontées, tes paliers et tes reprises apparaîtront ici.")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)
                } else {
                    VStack(alignment: .leading, spacing: RiseSpacing.m) {
                        ForEach(snapshot.events.prefix(4)) { event in
                            eventRow(event)
                        }
                    }
                }
            }
        }
    }

    private func eventRow(_ event: RecoveryEvent) -> some View {
        let (symbol, tint): (String, Color) = switch event.kind {
        case .urgeOvercome: ("hand.raised.fill", RiseColor.recovery)
        case .milestone: ("star.fill", RiseColor.gold)
        case .bet: ("arrow.uturn.backward", RiseColor.inkSecondary)
        }
        return HStack(alignment: .top, spacing: RiseSpacing.s) {
            CategoryIcon(systemImage: symbol, tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RiseColor.ink)
                Text(event.detail)
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(event.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))
                .font(.caption)
                .foregroundStyle(RiseColor.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Outils")
            RiseCard(padding: 0) {
                VStack(spacing: 0) {
                    toolRow("Noter une mise", systemImage: "plus.circle", action: onLogBet)
                    Divider().padding(.leading, 56)
                    toolRow("Historique des progrès", systemImage: "calendar") { onTool(.history) }
                    Divider().padding(.leading, 56)
                    toolRow("Périodes à risque", systemImage: "clock.badge.exclamationmark") { onTool(.vulnerability) }
                    Divider().padding(.leading, 56)
                    toolRow("Mon plan", systemImage: "list.bullet.clipboard") { onTool(.plan) }
                    Divider().padding(.leading, 56)
                    toolRow("Partager un bilan", systemImage: "person.2") { onTool(.share) }
                    Divider().padding(.leading, 56)
                    toolRow("Bloquer les sites de paris", systemImage: "hand.raised.slash") { onTool(.block) }
                }
            }
        }
    }

    private func toolRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: RiseSpacing.s) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(RiseColor.recovery)
                    .frame(width: 28)
                Text(title)
                    .font(.body)
                    .foregroundStyle(RiseColor.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(RiseColor.inkSecondary.opacity(0.6))
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.vertical, RiseSpacing.s + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var planInvitation: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Définis ton plan")
                    .font(.riseCardTitle)
                    .foregroundStyle(RiseColor.ink)
                Text("Réduire progressivement ou arrêter : choisis ton objectif et ta date de départ. Tu peux le modifier à tout moment.")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                Button("Commencer mon parcours") { onTool(.plan) }
                    .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            }
        }
    }
}

#Preview {
    NavigationStack { RecoveryView(snapshot: DemoData.recovery) }
}
