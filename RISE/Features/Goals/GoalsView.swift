import SwiftData
import SwiftUI

/// Objectifs et provisions branchés sur SwiftData (section de l'onglet Argent).
struct GoalsScreen: View {
    var moneySection: Binding<MoneySection>? = nil
    @Query private var goals: [SavingsGoal]
    @Query private var provisions: [Provision]
    @Query private var vault: [VaultDeposit]

    @State private var selectedGoal: SavingsGoal?
    @State private var isShowingVault = false
    @State private var selectedProvision: Provision?
    @State private var isCreatingGoal = false
    @State private var isCreatingProvision = false

    var body: some View {
        GoalsView(
            snapshot: SnapshotBuilder().goals(goals: goals, provisions: provisions),
            moneySection: moneySection,
            vault: VaultActions.summary(vault),
            onOpenVault: { isShowingVault = true },
            onSelectGoal: { id in selectedGoal = goals.first { $0.uuid == id } },
            onSelectProvision: { id in selectedProvision = provisions.first { $0.uuid == id } },
            onAddGoal: { isCreatingGoal = true },
            onAddProvision: { isCreatingProvision = true }
        )
        .navigationDestination(item: $selectedGoal) { GoalDetailView(goal: $0) }
        .navigationDestination(item: $selectedProvision) { ProvisionDetailView(provision: $0) }
        .navigationDestination(isPresented: $isShowingVault) { VaultView() }
        .sheet(isPresented: $isCreatingGoal) { GoalEditorView(goal: nil) }
        .sheet(isPresented: $isCreatingProvision) { ProvisionEditorView(provision: nil) }
    }
}

/// Objectifs d'épargne et provisions.
struct GoalsView: View {
    let snapshot: GoalsSnapshot
    var moneySection: Binding<MoneySection>? = nil
    /// Coffre « Mettre à l'abri » (1.4).
    var vault: VaultSummary? = nil
    var onOpenVault: () -> Void = {}
    var onSelectGoal: (UUID) -> Void = { _ in }
    var onSelectProvision: (UUID) -> Void = { _ in }
    var onAddGoal: (() -> Void)? = nil
    var onAddProvision: (() -> Void)? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                if let moneySection { MoneySectionPicker(selection: moneySection) }
                RiseCard(padding: RiseSpacing.l) {
                    VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                        Text("Épargne dans tes objectifs")
                            .font(.riseLabel)
                            .foregroundStyle(RiseColor.inkSecondary)
                        AmountText(minorUnits: snapshot.totalSaved, font: .riseHero)
                    }
                }

                if let vault {
                    Button(action: onOpenVault) { VaultCard(summary: vault) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Ouvre le coffre et le simulateur « Faire grandir »")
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

                SectionHeader(title: "Mis de côté")
                if snapshot.provisions.isEmpty {
                    emptyCard("Mets de côté un peu chaque mois pour une grosse dépense à venir, comme le loyer annuel.", systemImage: "calendar.badge.clock")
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
        .toolbar {
            if onAddGoal != nil || onAddProvision != nil {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let onAddGoal {
                            Button("Nouvel objectif", systemImage: "target", action: onAddGoal)
                        }
                        if let onAddProvision {
                            Button("Mettre de côté pour une échéance", systemImage: "calendar.badge.clock", action: onAddProvision)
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

// MARK: - Coffre « Mettre à l'abri » et « Faire grandir » (1.4, étape 4)

/// Carte du coffre dans Argent > Objectifs.
struct VaultCard: View {
    let summary: VaultSummary
    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: "lock.fill", tint: RiseColor.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mon coffre").font(.headline).foregroundStyle(RiseColor.ink)
                    Text(subtitle).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                AmountText(minorUnits: summary.locked + summary.available, font: .riseAmountSmall)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        if summary.count == 0 { return "Mets une somme à l'abri de tes envies, jusqu'à la date que tu choisis." }
        var text = "\(MoneyFormatter.string(summary.locked, currency: currency)) verrouillés"
        if let next = summary.nextUnlock {
            text += " · prochain déblocage le \(next.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))"
        }
        if summary.available > 0 { text += " · \(MoneyFormatter.string(summary.available, currency: currency)) disponibles" }
        return text
    }
}

/// Le coffre : sommes mises à l'abri, déblocage, et accès au simulateur « Faire grandir ».
struct VaultView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.riseCurrency) private var currency
    @Query(sort: \VaultDeposit.date, order: .reverse) private var deposits: [VaultDeposit]
    @Query(sort: \RecoveryPlan.startDate) private var plans: [RecoveryPlan]
    @Query private var entries: [LedgerEntry]
    @Query private var urges: [UrgeLog]

    @State private var isPuttingAside = false
    @State private var earlyWithdrawal: VaultDeposit?

    private var gate: GrowthGate.Status {
        let builder = SnapshotBuilder()
        let habits = plans.map { plan in
            GrowthGate.Habit(addiction: plan.addiction,
                             daysWithout: builder.recovery(entries: entries, urges: urges, plan: plan).summary.daysWithoutBet,
                             level: plan.level)
        }
        return GrowthGate.status(habits: habits)
    }

    var body: some View {
        let summary = VaultActions.summary(deposits)
        List {
            Section {
                VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                    Text("À l'abri").font(.riseLabel).foregroundStyle(RiseColor.inkSecondary)
                    AmountText(minorUnits: summary.locked + summary.available, font: .riseHero)
                    Text("RISE ne garde pas ton argent : range réellement la somme (compte épargne, épargne Mobile Money, tirelire). RISE la compte comme verrouillée et te rappelle de ne pas y toucher avant la date choisie.")
                        .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, RiseSpacing.xs)
                Button {
                    isPuttingAside = true
                } label: {
                    Label("Mettre à l'abri", systemImage: "lock.fill")
                }
            }

            if !deposits.isEmpty {
                Section("Mes sommes") {
                    ForEach(deposits) { deposit in depositRow(deposit) }
                }
            }

            Section {
                NavigationLink {
                    GrowthSimulatorView(gate: gate)
                } label: {
                    Label("Faire grandir (simulation)", systemImage: "chart.line.uptrend.xyaxis")
                }
            } footer: {
                Text("Pour voir ce que pourrait devenir ton épargne placée sur plusieurs années. Simulation seulement : RISE ne place pas d'argent.")
            }
        }
        .navigationTitle("Mon coffre")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPuttingAside) {
            PutAsideSheet(initialAmount: nil, source: .manual)
        }
        .confirmationDialog("Retirer avant la date ?", isPresented: Binding(get: { earlyWithdrawal != nil }, set: { if !$0 { earlyWithdrawal = nil } }), titleVisibility: .visible) {
            Button("Oui, c'est une vraie urgence", role: .destructive) {
                if let deposit = earlyWithdrawal { VaultActions.withdraw(deposit, in: modelContext) }
                earlyWithdrawal = nil
            }
            Button("Non, je laisse à l'abri", role: .cancel) { earlyWithdrawal = nil }
        } message: {
            Text("Tu avais choisi de protéger cette somme de tes envies. Si c'est une envie, attends : elle passera. Si c'est une vraie urgence (santé, famille), tu peux la retirer.")
        }
    }

    private func depositRow(_ deposit: VaultDeposit) -> some View {
        let locale = Locale(identifier: "fr_FR")
        return VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
            HStack {
                Text(MoneyFormatter.string(deposit.amount, currency: currency)).font(.headline).monospacedDigit()
                Spacer()
                if deposit.withdrawnAt != nil {
                    Text("Récupérée").font(.caption).foregroundStyle(RiseColor.inkSecondary)
                } else if deposit.isLocked() {
                    Label("Jusqu'au \(deposit.unlockDate.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))", systemImage: "lock.fill")
                        .font(.caption).foregroundStyle(RiseColor.gold)
                } else {
                    Label("Disponible", systemImage: "lock.open.fill").font(.caption).foregroundStyle(RiseColor.positive)
                }
            }
            Text("\(deposit.source.label)\(deposit.note.isEmpty ? "" : " · \(deposit.note)") · le \(deposit.date.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
                .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            if deposit.withdrawnAt == nil {
                if deposit.isLocked() {
                    Button("Retirer en cas d'urgence") { earlyWithdrawal = deposit }
                        .font(.footnote).tint(RiseColor.inkSecondary)
                } else {
                    Button("Récupérer cette somme") { VaultActions.withdraw(deposit, in: modelContext) }
                        .font(.footnote.weight(.semibold))
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Mettre une somme à l'abri : un montant et un seul réglage, la date de déblocage.
struct PutAsideSheet: View {
    var initialAmount: Int64?
    var source: VaultSource = .manual
    var note: String = ""
    var onDone: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query private var goals: [SavingsGoal]
    @State private var amountText = ""
    @State private var lock: VaultLock = .oneMonth

    private var dream: SavingsGoal? { goals.first { $0.isLifeGoal && !$0.isArchived } }
    private var amount: Int64 { MoneyFormatter.parse(amountText, currency: currency) ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("0", text: $amountText)
                            .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .onChange(of: amountText) { _, value in
                                let formatted = MoneyFormatter.formatInput(value, currency: currency)
                                if formatted != value { amountText = formatted }
                            }
                            .accessibilityLabel("Somme à mettre à l'abri")
                        Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
                    }
                } header: {
                    Text("Somme à mettre à l'abri")
                }

                Section {
                    Picker("Débloquer dans", selection: $lock) {
                        ForEach(VaultLock.allCases) { option in
                            Text(label(for: option)).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Je pourrai la récupérer dans")
                } footer: {
                    Text("Avant cette date, RISE te demandera si c'est une vraie urgence. Range réellement l'argent à part : RISE ne le détient pas.")
                }
            }
            .navigationTitle("Mettre à l'abri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Mettre à l'abri") {
                        VaultActions.putAside(amount: amount, lock: lock, dreamDate: dream?.targetDate, source: source, note: note, in: modelContext)
                        Haptics.success()
                        onDone()
                        dismiss()
                    }
                    .disabled(amount <= 0)
                }
            }
            .onAppear {
                if amountText.isEmpty, let initialAmount, initialAmount > 0 {
                    amountText = MoneyFormatter.inputString(initialAmount, currency: currency)
                }
            }
        }
    }

    private func label(for option: VaultLock) -> String {
        guard option == .dreamDate else { return option.label }
        if let date = dream?.targetDate, date > .now {
            return "\(option.label) (\(date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR")))))"
        }
        return "\(option.label) (6 mois sans date de rêve)"
    }
}

/// « Faire grandir » : simulateur pédagogique, profils Prudent et Équilibré seulement, au moins 1 an, sans cours en direct.
struct GrowthSimulatorView: View {
    let gate: GrowthGate.Status

    @Environment(\.riseCurrency) private var currency
    @State private var initialText = ""
    @State private var monthlyText = ""
    @State private var years = 5
    @State private var profile: GrowthProfile = .prudent

    private var initial: Int64 { MoneyFormatter.parse(initialText, currency: currency) ?? 0 }
    private var monthly: Int64 { MoneyFormatter.parse(monthlyText, currency: currency) ?? 0 }

    var body: some View {
        Form {
            switch gate {
            case .locked(let reason, let daysLeft):
                Section {
                    Label("Pas encore", systemImage: "lock.fill").font(.headline).foregroundStyle(RiseColor.ink)
                    Text(reason).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                    if let daysLeft {
                        Text("Encore \(daysLeft) jour\(daysLeft > 1 ? "s" : "") de stabilité.").font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.recovery)
                    }
                }
            case .open:
                simulator
            }
            Section {
                Text("Ceci est une simulation à but éducatif, pas un conseil en investissement. Les taux sont des hypothèses : un placement réel peut perdre de la valeur. Pour investir, adresse-toi à un établissement agréé (banque, SGI) et lis ses documents.")
                    .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .navigationTitle("Faire grandir")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var simulator: some View {
        Section("Ce que je place") {
            amountField("Au départ", text: $initialText)
            amountField("Chaque mois", text: $monthlyText)
            Stepper("Pendant \(years) an\(years > 1 ? "s" : "")", value: $years, in: GrowthSimulator.minimumYears...GrowthSimulator.maximumYears)
        }
        Section {
            Picker("Profil", selection: $profile) {
                ForEach(GrowthProfile.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(profile.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
        } header: {
            Text("Profil")
        } footer: {
            Text("Pas de profil « dynamique » : trop proche du pari. Et pas de cours en direct, pour ne pas regarder les chiffres bouger.")
        }
        if initial > 0 || monthly > 0 {
            let projection = GrowthSimulator.project(initial: initial, monthly: monthly, years: years, profile: profile)
            let rates = profile.yearlyRates
            Section("Dans \(years) an\(years > 1 ? "s" : "") (hypothèses)") {
                row("Tu auras versé", projection.invested)
                row("Scénario prudent (\(percent(rates.low)) par an)", projection.low)
                row("Scénario central (\(percent(rates.mid)) par an)", projection.mid)
                row("Scénario favorable (\(percent(rates.high)) par an)", projection.high)
            }
        }
    }

    private func amountField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .onChange(of: text.wrappedValue) { _, value in
                    let formatted = MoneyFormatter.formatInput(value, currency: currency)
                    if formatted != value { text.wrappedValue = formatted }
                }
                .accessibilityLabel(title)
            Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
        }
    }

    private func row(_ title: String, _ amount: Int64) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(MoneyFormatter.string(amount, currency: currency)).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func percent(_ value: Double) -> String {
        let rounded = (value * 100).rounded()
        return "\(rounded >= 0 ? "+" : "")\(Int(rounded)) %"
    }
}
