import SwiftData
import SwiftUI

/// « J'ai envie de dépenser » : on parle à RISE avant de dépenser.
/// RISE demande si c'est un besoin ou une envie, montre ce que la somme représente pour le budget
/// et pour le rêve, puis la personne choisit : renoncer, dépenser ou attendre 24 heures.
struct SpendingUrgeView: View {
    /// Envie mise en attente la veille, à trancher maintenant (règle des 24 heures).
    var existing: SpendingUrge? = nil

    private enum Step: Equatable { case describe, amount, needOrWant, decide, done }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.assistantTone) private var toneRaw = AssistantTone.gentle.rawValue

    @Query private var entries: [LedgerEntry]
    @Query private var budgetLines: [BudgetLine]
    @Query private var provisions: [Provision]
    @Query private var goals: [SavingsGoal]
    @Query private var urges: [UrgeLog]
    @Query(sort: \RecoveryPlan.startDate) private var plans: [RecoveryPlan]

    @State private var step: Step = .describe
    @State private var messages: [AssistantMessage] = []
    @State private var draft = ""
    @State private var amountText = ""
    @State private var intent = SpendingIntent(label: "", amount: nil, addiction: nil)
    @State private var urge: SpendingUrge?
    @State private var dictation = SpeechDictation()
    @State private var pausePlan: RecoveryPlan?
    @State private var isRecordingSpend = false
    @State private var showsSaveToDream = false

    private var tone: AssistantTone { AssistantTone(rawValue: toneRaw) ?? .gentle }
    private var amount: Int64 { intent.amount ?? 0 }
    private var home: HomeSnapshot {
        SnapshotBuilder().home(userName: userName, entries: entries, budgetLines: budgetLines, provisions: provisions,
                               goals: goals, urges: urges, plan: plans.first)
    }
    private var lifeGoal: SavingsGoal? { goals.first { $0.isLifeGoal && !$0.isArchived } }
    private var trackedPlan: RecoveryPlan? {
        guard let addiction = intent.addiction else { return nil }
        return plans.first { $0.addiction == addiction }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: RiseSpacing.s) {
                            ForEach(messages) { AssistantBubble(message: $0).id($0.id) }
                            if step == .decide || step == .done, let dream = home.lifeGoal {
                                LifeGoalCard(item: dream, line: nil).padding(.top, RiseSpacing.xs)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(RiseSpacing.m)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: messages.count) { _, _ in
                        withAnimation(.snappy) { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }
                inputPanel
                    .padding(RiseSpacing.m)
                    .background(RiseColor.surface.ignoresSafeArea(edges: .bottom))
            }
            .background(RiseColor.background)
            .navigationTitle("J'ai envie de dépenser")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .done ? "Fermer" : "Annuler") { close() }
                }
            }
            .onAppear(perform: start)
            .onChange(of: dictation.transcript) { _, text in
                if !text.isEmpty { draft = text }
            }
            .fullScreenCover(item: $pausePlan) { plan in
                UrgeFlowView(plan: plan)
            }
            .sheet(isPresented: $isRecordingSpend) {
                EntryEditorView(entry: nil, initialKind: .expense, initialCategory: trackedPlan?.category,
                                initialAmount: amount, initialTitle: intent.label) {
                    decide(.spent)
                }
            }
        }
    }

    // MARK: Réponses

    @ViewBuilder
    private var inputPanel: some View {
        switch step {
        case .describe:
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                HStack(spacing: RiseSpacing.xs) {
                    TextField("Ex. sortie ce soir, 25 000", text: $draft, axis: .vertical)
                        .lineLimit(1...3)
                        .submitLabel(.send)
                        .onSubmit(submitDescription)
                        .padding(.horizontal, RiseSpacing.s)
                        .padding(.vertical, RiseSpacing.xs + 2)
                        .background(RiseColor.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityLabel("Mon envie")
                    if dictation.isSupported {
                        Button {
                            Task { await dictation.toggle() }
                        } label: {
                            Image(systemName: dictation.isRecording ? "stop.circle.fill" : "mic.circle.fill").font(.title)
                        }
                        .tint(dictation.isRecording ? RiseColor.critical : RiseColor.accent)
                        .accessibilityLabel(dictation.isRecording ? "Arrêter la dictée" : "Parler à RISE")
                    }
                    Button(action: submitDescription) {
                        Image(systemName: "arrow.up.circle.fill").font(.title)
                    }
                    .tint(RiseColor.accent)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Envoyer")
                }
                if let error = dictation.errorMessage {
                    Text(error).font(.caption).foregroundStyle(RiseColor.inkSecondary)
                } else if dictation.isRecording {
                    Text("Je t'écoute…").font(.caption).foregroundStyle(RiseColor.accent)
                }
            }
        case .amount:
            VStack(spacing: RiseSpacing.s) {
                AmountField(text: $amountText, font: .system(size: 32, weight: .semibold, design: .rounded), autoFocus: true)
                Button("Continuer", action: submitAmount)
                    .buttonStyle(.risePrimary)
                    .disabled((MoneyFormatter.parse(amountText, currency: currency) ?? 0) <= 0)
            }
        case .needOrWant:
            HStack(spacing: RiseSpacing.s) {
                Button("C'est un besoin") { answerNeed(true) }
                    .buttonStyle(.riseSecondary)
                Button("C'est une envie") { answerNeed(false) }
                    .buttonStyle(.risePrimary)
            }
        case .decide:
            VStack(spacing: RiseSpacing.s) {
                if let plan = trackedPlan {
                    Button {
                        pausePlan = plan
                    } label: {
                        Label("Faire la pause guidée", systemImage: "wind")
                    }
                    .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
                }
                Button {
                    decide(.renounced)
                } label: {
                    Label("J'y renonce", systemImage: "hand.raised.fill")
                }
                .buttonStyle(.risePrimary)
                HStack(spacing: RiseSpacing.s) {
                    Button("J'attends 24 h") { decide(.waiting) }
                        .buttonStyle(.riseSecondary)
                    Button("Je dépense") { isRecordingSpend = true }
                        .buttonStyle(.riseSecondary)
                }
            }
        case .done:
            VStack(spacing: RiseSpacing.s) {
                if showsSaveToDream, let goal = lifeGoal {
                    Button {
                        saveToDream(goal)
                    } label: {
                        Text("Je mets \(MoneyFormatter.string(amount, currency: currency)) de côté pour mon rêve")
                            .multilineTextAlignment(.center)
                    }
                    .buttonStyle(.risePrimary)
                }
                Button("Fermer") { close() }
                    .buttonStyle(showsSaveToDream ? AnyButtonStyle(RiseSecondaryButtonStyle()) : AnyButtonStyle(RisePrimaryButtonStyle()))
            }
        }
    }

    // MARK: Déroulé

    private func start() {
        guard messages.isEmpty else { return }
        if let existing {
            urge = existing
            intent = SpendingIntent(label: existing.label, amount: existing.amount, addiction: existing.addiction)
            say("Hier, tu voulais : \(existing.label) (\(MoneyFormatter.string(existing.amount, currency: currency))). Tu en as encore envie ?")
            showImpact(isNeed: existing.isNeed, reflect: false)
        } else {
            say(SpendingVoice.ask)
        }
    }

    private func submitDescription() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        dictation.stop()
        say(user: text)
        draft = ""
        intent = SpendingIntentParser.parse(text, currency: currency)
        if intent.amount == nil {
            ask(SpendingVoice.askAmount, next: .amount)
        } else {
            ask(SpendingVoice.needOrWant, next: .needOrWant)
        }
    }

    private func submitAmount() {
        guard let value = MoneyFormatter.parse(amountText, currency: currency), value > 0 else { return }
        intent.amount = value
        say(user: MoneyFormatter.string(value, currency: currency))
        ask(SpendingVoice.needOrWant, next: .needOrWant)
    }

    private func answerNeed(_ isNeed: Bool) {
        say(user: isNeed ? "C'est un besoin" : "C'est une envie")
        let record = SpendingUrge(label: intent.label, amount: amount, isNeed: isNeed)
        record.addiction = intent.addiction
        modelContext.insert(record)
        try? modelContext.save()
        urge = record
        showImpact(isNeed: isNeed, reflect: true)
    }

    private func showImpact(isNeed: Bool, reflect: Bool) {
        if reflect { say(SpendingVoice.reflect(isNeed: isNeed, tone: tone)) }
        let impact = SpendingImpactCalculator.impact(amount: amount, remainingBudget: home.plannedBudget > 0 ? home.remaining : 0, dream: home.lifeGoal)
        let lines = SpendingVoice.impactLines(impact, currency: currency)
        for line in lines { say(line) }
        if let addiction = intent.addiction {
            say(SpendingVoice.harm(addiction))
        }
        personalize(impact: impact, lines: lines, isNeed: isNeed)
        withAnimation(.snappy) { step = .decide }
    }

    private func decide(_ outcome: SpendingUrgeOutcome) {
        guard let urge else { return }
        urge.outcome = outcome
        urge.decidedAt = .now
        NotificationService.cancelWaitReminder(id: urge.uuid)
        switch outcome {
        case .renounced:
            say(user: "J'y renonce")
            say(SpendingVoice.renounced(amount: amount, tone: tone, currency: currency))
            showsSaveToDream = lifeGoal != nil
            Haptics.success()
        case .waiting:
            let remindAt = Calendar.rise.date(byAdding: .day, value: 1, to: .now) ?? .now.addingTimeInterval(86_400)
            urge.remindAt = remindAt
            say(user: "J'attends 24 h")
            say(SpendingVoice.waiting)
            let label = urge.label
            let money = MoneyFormatter.string(urge.amount, currency: currency)
            let id = urge.uuid
            Task { await NotificationService.scheduleWaitReminder(id: id, label: label, amount: money, at: remindAt) }
        case .spent:
            say(user: "Je dépense")
            say(SpendingVoice.spent)
        case .pending:
            break
        }
        try? modelContext.save()
        withAnimation(.snappy) { step = .done }
    }

    private func saveToDream(_ goal: SavingsGoal) {
        modelContext.insert(LedgerEntry(amount: amount, kind: .savingDeposit, title: "Envie refusée : \(intent.label)", goal: goal))
        try? modelContext.save()
        Haptics.success()
        showsSaveToDream = false
        say("C'est fait : \(MoneyFormatter.string(amount, currency: currency)) de plus pour « \(goal.name) ».")
    }

    private func close() {
        dictation.stop()
        // Une envie abandonnée en cours de route n'est pas gardée.
        if let urge, urge.outcome == .pending, existing == nil {
            modelContext.delete(urge)
            try? modelContext.save()
        }
        dismiss()
    }

    // MARK: Éléments

    private func say(_ text: String) { messages.append(AssistantMessage(role: .rise, text: text)) }
    private func say(user text: String) { messages.append(AssistantMessage(role: .user, text: text)) }

    private func ask(_ question: String, next: Step) {
        say(question)
        withAnimation(.snappy) { step = next }
    }

    /// Un commentaire de RISE rédigé par le modèle d'Apple, à partir des seuls chiffres calculés par l'app.
    private func personalize(impact: SpendingImpact, lines: [String], isNeed: Bool) {
        guard AssistantModel.isAvailable else { return }
        var facts = ["Dépense envisagée : \(intent.label), \(MoneyFormatter.string(amount, currency: currency)).",
                     isNeed ? "La personne dit que c'est un besoin." : "La personne dit que c'est une envie."]
        facts += lines
        if let dream = home.lifeGoal { facts.append("Son rêve : \(dream.name).") }
        let prompt = facts.joined(separator: "\n") + "\nDonne-lui un conseil personnel et concret pour décider, sans répéter les chiffres."
        let tone = tone
        Task {
            guard let reply = await AssistantModel.shortReply(to: prompt, tone: tone) else { return }
            withAnimation { messages.append(AssistantMessage(role: .rise, text: reply)) }
        }
    }
}

/// Permet de choisir un style de bouton à l'exécution.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
