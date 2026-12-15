import SwiftData
import SwiftUI

/// Parcours « J'ai envie de… » en deux gestes : une pause pour respirer (que l'on peut passer),
/// puis un seul écran pour dire si l'on a tenu bon ou craqué. Une envie s'enregistre sans jugement.
struct UrgeFlowView: View {
    let plan: RecoveryPlan

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query private var goals: [SavingsGoal]

    private enum Step: Int, CaseIterable { case pause, outcome, done }

    @State private var step: Step = .pause
    @State private var pauseCompleted = false
    @State private var mood: Mood?
    @State private var avoidedText = ""
    @State private var betText = ""
    @State private var outcome: UrgeOutcome?
    @State private var isNotingSlip = false
    @State private var idea = UrgeFlowView.alternatives.randomElement() ?? "Marcher 10 minutes"

    static let alternatives = [
        "Marcher 10 minutes", "Appeler un proche", "Boire un grand verre d'eau", "Faire quelques pompes",
        "Écouter de la musique", "Prendre une douche", "Regarder mes objectifs", "Écrire ce que je ressens",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RiseSpacing.l) {
                    switch step {
                    case .pause:
                        BreathingPauseView { completed in
                            pauseCompleted = completed
                            advance(to: .outcome)
                        }
                        .frame(maxWidth: .infinity)
                    case .outcome: outcomeStep
                    case .done: doneStep
                    }
                }
                .padding(RiseSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(RiseColor.background)
            .navigationTitle(step == .done ? "" : plan.addiction.urgeTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .done ? "Fermer" : "Quitter") { dismiss() }
                }
            }
        }
    }

    // MARK: Étapes

    private var outcomeStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                Text("Où en est l'envie ?").font(.title2.weight(.semibold)).foregroundStyle(RiseColor.ink)
                Text("Réponds honnêtement : il n'y a pas de mauvaise réponse.").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            }

            Label("Idée : \(idea.lowercased()) pendant que l'envie redescend.", systemImage: "lightbulb")
                .font(.subheadline)
                .foregroundStyle(RiseColor.ink)
                .padding(RiseSpacing.s + 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))

            moodChips

            if !isNotingSlip {
                amountRow(title: "Somme que je garde", text: $avoidedText)

                Button {
                    outcome = .resisted
                    save()
                } label: {
                    Label("J'ai tenu bon", systemImage: "hand.raised.fill")
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))

                Button {
                    withAnimation(.snappy) { isNotingSlip = true }
                } label: {
                    Label(plan.addiction.gaveInLabel, systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            } else {
                amountRow(title: plan.addiction.spendingNoun == "Mises" ? "Montant misé" : "Montant dépensé", text: $betText)
                Text("Ce n'est pas un échec. Noter cette dépense t'aide à mieux comprendre tes habitudes, et le parcours continue.")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                Button("Enregistrer") {
                    outcome = .bet
                    save()
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                Button("Finalement, j'ai tenu bon") {
                    withAnimation(.snappy) { isNotingSlip = false }
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity)
                .tint(RiseColor.recovery)
            }

            if let goal = goals.filter({ !$0.isArchived }).first {
                Label("Pense à ton objectif « \(goal.name) » : chaque envie surmontée t'en rapproche.", systemImage: goal.symbolName)
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .onAppear {
            if avoidedText.isEmpty, plan.usualBetAmount > 0 {
                avoidedText = MoneyFormatter.inputString(plan.usualBetAmount, currency: currency)
            }
        }
    }

    /// Humeur facultative : elle alimente l'analyse des moments à risque.
    private var moodChips: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            Text("Comment te sens-tu ? (facultatif)").font(.footnote.weight(.medium)).foregroundStyle(RiseColor.inkSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: RiseSpacing.xs) {
                    ForEach(Mood.allCases) { option in
                        Button {
                            mood = mood == option ? nil : option
                        } label: {
                            Label(option.label, systemImage: option.symbol)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, RiseSpacing.s)
                                .frame(minHeight: 36)
                                .foregroundStyle(mood == option ? RiseColor.onTint : RiseColor.ink)
                                .background(mood == option ? RiseColor.recovery : RiseColor.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(mood == option ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var doneStep: some View {
        VStack(spacing: RiseSpacing.m) {
            Image(systemName: outcome == .resisted ? "checkmark.seal.fill" : "arrow.clockwise.heart.fill")
                .font(.system(size: 64))
                .foregroundStyle(RiseColor.recovery)
                .padding(.top, RiseSpacing.xxl)
            Text(outcome == .resisted ? "Bravo, tu as tenu bon." : "Merci de l'avoir noté.")
                .font(.title2.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            Text(outcome == .resisted
                 ? "Chaque envie surmontée renforce ta capacité à dire non. Ton argent reste à toi."
                 : "Un écart n'efface pas tes progrès. Demain est un nouveau départ, et RISE reste à tes côtés.")
                .font(.body)
                .foregroundStyle(RiseColor.inkSecondary)
                .multilineTextAlignment(.center)
            Button("Fermer") { dismiss() }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .padding(.top, RiseSpacing.l)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Éléments

    private func amountRow(title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            Spacer()
            TextField("0", text: text)
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 140)
                .onChange(of: text.wrappedValue) { _, value in
                    let formatted = MoneyFormatter.formatInput(value, currency: currency)
                    if formatted != value { text.wrappedValue = formatted }
                }
            Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
        }
        .padding(RiseSpacing.s + 2)
        .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
    }

    private func advance(to next: Step) {
        withAnimation(.snappy) { step = next }
    }

    private func save() {
        guard let outcome else { return }
        let avoided = outcome == .resisted ? (MoneyFormatter.parse(avoidedText, currency: currency) ?? 0) : 0
        let urge = UrgeLog(
            intensity: 3, mood: mood ?? .calm, pauseCompleted: pauseCompleted, outcome: outcome, avoidedAmount: avoided
        )
        modelContext.insert(urge)
        urge.plan = plan
        if outcome == .bet, let amount = MoneyFormatter.parse(betText, currency: currency), amount > 0 {
            modelContext.insert(LedgerEntry(amount: amount, kind: .expense, title: plan.displayName, category: plan.category))
        }
        try? modelContext.save()
        Haptics.success()
        advance(to: .done)
    }
}
