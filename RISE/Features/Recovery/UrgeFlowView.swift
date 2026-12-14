import SwiftData
import SwiftUI

/// Parcours « J'ai envie de parier » : pause, état d'esprit, activité alternative, issue.
/// Une envie s'enregistre sans jugement, qu'elle soit surmontée ou non.
struct UrgeFlowView: View {
    let plan: RecoveryPlan?
    let bettingCategory: BudgetCategory?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query private var goals: [SavingsGoal]

    private enum Step: Int, CaseIterable { case pause, feeling, alternative, outcome, done }

    @State private var step: Step = .pause
    @State private var pauseCompleted = false
    @State private var intensity = 3
    @State private var mood: Mood?
    @State private var trigger = ""
    @State private var alternative: String?
    @State private var avoidedText = ""
    @State private var betText = ""
    @State private var outcome: UrgeOutcome?

    static let alternatives = [
        "Marcher 10 minutes", "Appeler un proche", "Boire un grand verre d'eau", "Faire quelques pompes",
        "Écouter de la musique", "Prendre une douche", "Regarder mes objectifs", "Écrire ce que je ressens",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RiseSpacing.l) {
                    if step != .done {
                        ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count - 1))
                            .tint(RiseColor.recovery)
                    }
                    switch step {
                    case .pause:
                        BreathingPauseView { completed in
                            pauseCompleted = completed
                            advance(to: .feeling)
                        }
                        .frame(maxWidth: .infinity)
                    case .feeling: feelingStep
                    case .alternative: alternativeStep
                    case .outcome: outcomeStep
                    case .done: doneStep
                    }
                }
                .padding(RiseSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(RiseColor.background)
            .navigationTitle(step == .done ? "" : "Envie de parier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .done ? "Fermer" : "Quitter") { dismiss() }
                }
            }
        }
    }

    // MARK: Étapes

    private var feelingStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            stepTitle("Comment te sens-tu ?", subtitle: "Noter ce que tu ressens aide à repérer ce qui déclenche tes envies.")

            Text("Intensité de l'envie").font(.riseCardTitle)
            HStack(spacing: RiseSpacing.xs) {
                ForEach(1...5, id: \.self) { level in
                    Button {
                        intensity = level
                    } label: {
                        Text("\(level)")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(intensity == level ? RiseColor.onTint : RiseColor.ink)
                            .background(intensity == level ? RiseColor.recovery : RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.chip, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Intensité \(level) sur 5")
                }
            }

            Text("Humeur").font(.riseCardTitle)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: RiseSpacing.xs)], spacing: RiseSpacing.xs) {
                ForEach(Mood.allCases) { option in
                    Button {
                        mood = option
                    } label: {
                        Label(option.label, systemImage: option.symbol)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(mood == option ? RiseColor.onTint : RiseColor.ink)
                            .background(mood == option ? RiseColor.recovery : RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.chip, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            TextField("Qu'est-ce qui a déclenché l'envie ? (facultatif)", text: $trigger, axis: .vertical)
                .lineLimit(1...3)
                .padding(RiseSpacing.s)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))

            Button("Continuer") { advance(to: .alternative) }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    private var alternativeStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            stepTitle("Et si tu faisais autre chose ?", subtitle: "Choisis une activité pour les 10 prochaines minutes.")

            ForEach(Self.alternatives, id: \.self) { option in
                Button {
                    alternative = option
                } label: {
                    HStack {
                        Text(option).foregroundStyle(RiseColor.ink)
                        Spacer()
                        Image(systemName: alternative == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(alternative == option ? RiseColor.recovery : RiseColor.inkSecondary)
                    }
                    .padding(RiseSpacing.s + 2)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if let goal = goals.filter({ !$0.isArchived }).first {
                RiseCard {
                    Label("Pense à ton objectif « \(goal.name) » : chaque mise évitée t'en rapproche.", systemImage: goal.symbolName)
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }

            Button("Continuer") { advance(to: .outcome) }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    private var outcomeStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            stepTitle("Où en est l'envie ?", subtitle: "Réponds honnêtement : il n'y a pas de mauvaise réponse.")

            choice(.resisted, title: "L'envie est passée, je ne parie pas", systemImage: "hand.raised.fill")
            if outcome == .resisted {
                amountRow(title: "Somme que je garde (estimation)", text: $avoidedText)
            }
            choice(.bet, title: "J'ai parié", systemImage: "arrow.uturn.backward")
            if outcome == .bet {
                amountRow(title: "Montant misé", text: $betText)
                Text("Ce n'est pas un échec. Noter ta mise t'aide à mieux comprendre tes habitudes, et le parcours continue.")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
            }

            Button("Enregistrer", action: save)
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .disabled(outcome == nil)
        }
        .onAppear {
            if avoidedText.isEmpty, let usual = plan?.usualBetAmount, usual > 0 {
                avoidedText = MoneyFormatter.inputString(usual, currency: currency)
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
                 : "Une mise n'efface pas tes progrès. Demain est un nouveau départ, et RISE reste à tes côtés.")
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

    private func stepTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(RiseColor.ink)
            Text(subtitle).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
        }
    }

    private func choice(_ value: UrgeOutcome, title: String, systemImage: String) -> some View {
        Button {
            outcome = value
        } label: {
            HStack(spacing: RiseSpacing.s) {
                Image(systemName: systemImage).foregroundStyle(RiseColor.recovery).frame(width: 28)
                Text(title).foregroundStyle(RiseColor.ink)
                Spacer()
                Image(systemName: outcome == value ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(outcome == value ? RiseColor.recovery : RiseColor.inkSecondary)
            }
            .padding(RiseSpacing.s + 2)
            .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
    }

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
            intensity: intensity, mood: mood ?? .calm, trigger: trigger.trimmingCharacters(in: .whitespacesAndNewlines),
            pauseCompleted: pauseCompleted, alternative: alternative ?? "", outcome: outcome, avoidedAmount: avoided
        )
        modelContext.insert(urge)
        if outcome == .bet, let amount = MoneyFormatter.parse(betText, currency: currency), amount > 0 {
            modelContext.insert(LedgerEntry(amount: amount, kind: .expense, title: "Pari", note: trigger, category: bettingCategory))
        }
        if plan == nil {
            modelContext.insert(RecoveryPlan(startDate: .now, mode: .stop))
        }
        try? modelContext.save()
        Haptics.success()
        advance(to: .done)
    }
}
