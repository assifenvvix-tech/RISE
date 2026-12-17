import SwiftData
import SwiftUI

/// Outils du parcours Recovery.
enum RecoveryTool: String, Identifiable, Hashable {
    case history, plan, addHabit, coach, blocking

    var id: Self { self }
}

/// Pastille de choix de l'addiction affichée.
struct HabitChip: Identifiable, Equatable {
    let id: UUID
    var name: String
    var symbol: String
}

/// Onglet Recovery, branché sur SwiftData.
struct RecoveryTab: View {
    var body: some View {
        NavigationStack {
            if LaunchOptions.useDemoData {
                RecoveryView(snapshot: DemoData.recovery, hasPlan: true, coachTips: DemoData.coachTips)
            } else {
                RecoveryScreen()
            }
        }
    }
}

private struct RecoveryScreen: View {
    @Environment(\.riseCurrency) private var currency
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKey.trustedContactName) private var partnerName = ""
    @AppStorage(SettingsKey.trustedContactDetail) private var partnerDetail = ""
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \UrgeLog.date, order: .reverse) private var urges: [UrgeLog]
    @Query(sort: \RecoveryPlan.startDate) private var plans: [RecoveryPlan]
    @Query private var goals: [SavingsGoal]

    @State private var selectedPlanID: UUID?
    @State private var isUrgeFlowPresented = false
    @State private var isLoggingBet = false
    @State private var tool: RecoveryTool?
    @State private var isEditingPlan = false
    @State private var isAddingHabit = false
    @State private var isCoachPresented = false
    let router = AppRouter.shared

    private var plan: RecoveryPlan? { plans.first { $0.uuid == selectedPlanID } ?? plans.first }
    private var builder: SnapshotBuilder { SnapshotBuilder() }

    var body: some View {
        let snapshot = builder.recovery(entries: entries, urges: urges, plan: plan)
        let coachContext = plan.map { builder.coachContext(plan: $0, snapshot: snapshot, entries: entries, urges: urges, goals: goals) }
        let review = plan.map { builder.weeklyReview(plan: $0, snapshot: snapshot, entries: entries, urges: urges, hasPartner: !partnerName.isEmpty) }
        RecoveryView(
            snapshot: snapshot,
            hasPlan: plan != nil,
            habits: plans.map { HabitChip(id: $0.uuid, name: $0.displayName, symbol: $0.addiction.symbol) },
            selectedHabit: plan?.uuid,
            coachTips: coachContext.map { CoachService().tips(for: $0, currency: currency) } ?? [],
            coachAvailability: AICoachAvailability.current,
            review: review,
            levelDate: plan?.levelAssessedAt,
            partnerPhone: UrgeFlowView.phoneURL(partnerDetail),
            partnerName: partnerName,
            onApplyLimit: { newLimit in
                plan?.weeklyLimit = newLimit
                try? modelContext.save()
                Haptics.success()
            },
            onSelectHabit: { selectedPlanID = $0 },
            onUrge: { isUrgeFlowPresented = true },
            onLogBet: { isLoggingBet = true },
            onTool: { selected in
                switch selected {
                case .plan: isEditingPlan = true
                case .addHabit: isAddingHabit = true
                case .coach: isCoachPresented = true
                default: tool = selected
                }
            }
        )
        .toolbar {
            if !plans.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button { isAddingHabit = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Ajouter une habitude")
                }
            }
        }
        .task(id: plans.count) {
            // Réévaluation hebdomadaire du niveau de dépendance (et première évaluation d'une nouvelle habitude).
            try? RecoveryActions.reassessLevels(in: modelContext)
        }
        .onChange(of: router.pending, initial: true) { _, _ in
            if router.consume(.urge) {
                if plan != nil { isUrgeFlowPresented = true } else { isAddingHabit = true }
            }
        }
        .fullScreenCover(isPresented: $isUrgeFlowPresented) {
            if let plan { UrgeFlowView(plan: plan) }
        }
        .sheet(isPresented: $isLoggingBet) {
            EntryEditorView(entry: nil, initialKind: .expense, initialCategory: plan?.category)
        }
        .sheet(isPresented: $isEditingPlan) {
            RecoveryPlanEditor(plan: plan, snapshot: snapshot)
        }
        .sheet(isPresented: $isAddingHabit) {
            AddictionSetupView(alreadyTracked: Set(plans.map(\.addiction)))
        }
        .sheet(isPresented: $isCoachPresented) {
            if let coachContext { CoachChatView(context: coachContext) }
        }
        .navigationDestination(item: $tool) { tool in
            switch tool {
            case .history:
                RecoveryHistoryView(events: snapshot.events, bets: builder.bets(from: entries, plan: plan, urges: urges), urges: builder.urges(urges, for: plan).map(\.value))
            case .blocking:
                ScreenTimeGuideView(addictions: plans.map(\.addiction))
            case .plan, .addHabit, .coach:
                EmptyView()
            }
        }
    }
}

/// Tableau de bord du parcours Recovery pour une addiction.
struct RecoveryView: View {
    let snapshot: RecoverySnapshot
    var hasPlan: Bool = true
    var habits: [HabitChip] = []
    var selectedHabit: UUID? = nil
    var coachTips: [CoachTip] = []
    var coachAvailability: AICoachAvailability = .unsupported
    /// Bilan de la semaine et niveau de dépendance (1.4, étape 3).
    var review: WeeklyReview? = nil
    var levelDate: Date? = nil
    var partnerPhone: URL? = nil
    var partnerName: String = ""
    var onApplyLimit: ((Int64) -> Void)? = nil
    var onSelectHabit: (UUID) -> Void = { _ in }
    var onUrge: () -> Void = {}
    var onLogBet: () -> Void = {}
    var onTool: (RecoveryTool) -> Void = { _ in }

    @Environment(\.riseCurrency) private var currency
    @State private var tipIndex = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                if !hasPlan {
                    planInvitation
                } else {
                    if habits.count > 1 { habitPicker }
                    streakCard

                    Button(action: onUrge) {
                        Label(snapshot.addiction.urgeChoice, systemImage: "hand.raised.fill")
                    }
                    .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                    .accessibilityHint("Ouvre le mode SOS et la boîte à outils pour traverser l'envie")
                }

                if hasPlan {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: RiseSpacing.s), GridItem(.flexible())], spacing: RiseSpacing.s) {
                    metricTile(title: "Envies surmontées", value: "\(snapshot.summary.urgesOvercome) sur \(snapshot.urgesTotal)", systemImage: "hand.raised")
                    if snapshot.addiction.isFinancial {
                        metricTile(title: "Argent gardé", value: MoneyFormatter.string(snapshot.summary.avoidedAmount, currency: currency), systemImage: "leaf")
                        metricTile(title: "\(snapshot.addiction.spendingNoun) ce mois", value: MoneyFormatter.string(snapshot.summary.betSpendingThisMonth, currency: currency), systemImage: snapshot.addiction.symbol)
                    }
                    metricTile(title: "Plus longue série", value: "\(snapshot.longestStreak) jours", systemImage: "flame")
                }

                if let limit = snapshot.weeklyLimit {
                    weeklyLimitCard(limit: limit)
                }

                if let review {
                    levelCard(review)
                    if review.level == .severe { professionalCard }
                    weeklyReviewCard(review)
                }

                if snapshot.pastSpending > 0 || snapshot.monthlyCost > 0 {
                    costCard
                }

                coach
                journal
                tools
                }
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
                    Text(snapshot.addiction.withoutLabel)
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
                    if snapshot.addiction.isFinancial {
                        toolRow("Noter un écart", systemImage: "plus.circle", action: onLogBet)
                        Divider().padding(.leading, 56)
                    }
                    toolRow("Journal et moments à risque", systemImage: "calendar") { onTool(.history) }
                    Divider().padding(.leading, 56)
                    toolRow("Mon plan", systemImage: "list.bullet.clipboard") { onTool(.plan) }
                    Divider().padding(.leading, 56)
                    toolRow("Bloquer applis et sites", systemImage: "hand.raised.slash") { onTool(.blocking) }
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

    private var habitPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: RiseSpacing.xs) {
                ForEach(habits) { habit in
                    let isSelected = habit.id == selectedHabit
                    Button { onSelectHabit(habit.id) } label: {
                        Label(habit.name, systemImage: habit.symbol)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, RiseSpacing.s)
                            .padding(.vertical, RiseSpacing.xs)
                            .foregroundStyle(isSelected ? RiseColor.onTint : RiseColor.ink)
                            .background(isSelected ? RiseColor.recovery : RiseColor.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Niveau de dépendance et bilan de la semaine

    private func levelCard(_ review: WeeklyReview) -> some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                HStack(spacing: RiseSpacing.s) {
                    CategoryIcon(systemImage: review.level.symbol, tint: review.level == .severe ? RiseColor.warning : RiseColor.recovery, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Dépendance : \(review.level.label.lowercased())").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                        Text(levelDate.map { "Réévaluée chaque semaine · dernier bilan le \($0.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_FR"))))" } ?? "Réévaluée chaque semaine")
                            .font(.caption).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                Text(review.level.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(review.level.tools, id: \.self) { tool in
                    Label(tool, systemImage: "checkmark").font(.footnote).foregroundStyle(RiseColor.ink)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var professionalCard: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Label("Tu n'as pas à y arriver seul", systemImage: "cross.case").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                Text("Un médecin, un pharmacien ou un centre d'addictologie peut t'aider : c'est confidentiel, et ça marche. En cas de danger, appelle les urgences de ton pays.")
                    .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let partnerPhone {
                    Link(destination: partnerPhone) {
                        Label("Appeler \(partnerName.isEmpty ? "mon partenaire" : partnerName)", systemImage: "phone.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
                }
            }
        }
    }

    private func weeklyReviewCard(_ review: WeeklyReview) -> some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Text("Ta semaine").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                Text("\(review.urges) envie\(review.urges > 1 ? "s" : ""), \(review.held) surmontée\(review.held > 1 ? "s" : ""), \(review.relapses) rechute\(review.relapses > 1 ? "s" : "").")
                    .font(.subheadline.weight(.medium)).foregroundStyle(RiseColor.ink)
                Text(review.trend).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(review.advice, id: \.self) { line in
                    Label(line, systemImage: "lightbulb").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let newLimit = review.suggestedWeeklyLimit, let onApplyLimit {
                    Button {
                        onApplyLimit(newLimit)
                    } label: {
                        Text("Semaine tenue : baisser ma limite à \(MoneyFormatter.string(newLimit, currency: currency))").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
                }
            }
        }
    }

    private var costCard: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Text("Ce que cette habitude coûte").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                if snapshot.pastSpending > 0 {
                    HStack {
                        Text("Avant RISE, environ").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                        Spacer()
                        Text(MoneyFormatter.string(snapshot.pastSpending, currency: currency)).font(.riseAmountRow).foregroundStyle(RiseColor.ink)
                    }
                }
                if snapshot.monthlyCost > 0 {
                    HStack {
                        Text("Par mois, au rythme d'avant").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                        Spacer()
                        Text(MoneyFormatter.string(snapshot.monthlyCost, currency: currency)).font(.riseAmountRow).foregroundStyle(RiseColor.ink)
                    }
                }
            }
        }
    }

    private var coach: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Ton coach")
            RiseCard {
                VStack(alignment: .leading, spacing: RiseSpacing.m) {
                    // Un seul conseil à la fois : le plus important d'abord (sécurité, argent…).
                    if !coachTips.isEmpty {
                        let tip = coachTips[tipIndex % coachTips.count]
                        HStack(alignment: .top, spacing: RiseSpacing.s) {
                            CategoryIcon(systemImage: tip.symbol, tint: tip.kind == .safety ? RiseColor.critical : RiseColor.recovery, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tip.title).font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
                                Text(tip.message).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .id(tip.id)
                        .transition(.opacity)
                        if coachTips.count > 1 {
                            Button {
                                withAnimation(.snappy) { tipIndex = (tipIndex + 1) % coachTips.count }
                            } label: {
                                Label("Autre conseil (\(tipIndex % coachTips.count + 1)/\(coachTips.count))", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.footnote.weight(.medium))
                            }
                            .tint(RiseColor.recovery)
                        }
                    }
                    switch coachAvailability {
                    case .available:
                        Button { onTool(.coach) } label: {
                            Label("Parler au coach", systemImage: "bubble.left.and.text.bubble.right")
                        }
                        .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
                    case .notReady(let reason):
                        Text(reason).font(.caption).foregroundStyle(RiseColor.inkSecondary)
                    case .unsupported:
                        EmptyView()
                    }
                }
            }
        }
    }

    private var planInvitation: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Une habitude te coûte ?")
                    .font(.riseCardTitle)
                    .foregroundStyle(RiseColor.ink)
                Text("Paris, jeux d'argent, alcool, tabac, achats compulsifs, mais aussi procrastination ou grignotage… Réponds à 4 questions : RISE mesure ce que cette habitude t'a coûté et t'accompagne pour réduire ou arrêter.")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                Button("Choisir une habitude") { onTool(.addHabit) }
                    .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
            }
        }
    }
}

#Preview {
    NavigationStack { RecoveryView(snapshot: DemoData.recovery) }
}
