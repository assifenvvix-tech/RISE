import PhotosUI
import SwiftData
import SwiftUI

/// Questionnaire rapide : choix des addictions, puis 4 questions par addiction
/// (fréquence, ancienneté, montant par jour ou par semaine, objectif), et estimation immédiate.
struct AddictionSetupView: View {
    /// Addictions déjà suivies : elles ne sont pas proposées à nouveau.
    var alreadyTracked: Set<AddictionKind> = []
    /// Vrai pendant le premier lancement : propose « Aucune » et n'affiche pas de bouton Fermer.
    var isOnboarding = false
    var onFinish: () -> Void = {}
    /// Réponses préremplies (captures d'écran automatiques uniquement).
    var preview: AddictionAnswers? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.riseCurrency) private var currency
    @Environment(\.dismiss) private var dismiss

    private enum Stage: Equatable { case choose, questions(Int), summary }

    @State private var stage: Stage = .choose
    @State private var selection: [AddictionKind] = []
    @State private var answers: [AddictionKind: AddictionAnswers] = [:]
    @State private var amountTexts: [AddictionKind: String] = [:]
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Group {
                    switch stage {
                    case .choose: chooseStage
                    case .questions(let index): questionsStage(selection[index])
                    case .summary: summaryStage
                    }
                }
                .padding(RiseSpacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(RiseColor.background.ignoresSafeArea())
        .animation(.snappy, value: stage)
        .onAppear {
            guard let preview, selection.isEmpty else { return }
            selection = [preview.addiction]
            answers[preview.addiction] = preview
            amountTexts[preview.addiction] = MoneyFormatter.inputString(preview.amount, currency: currency)
            stage = .questions(0)
        }
    }

    // MARK: Choix

    private var chooseStage: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            title(isOnboarding ? "Une habitude à changer ?" : "Ajouter une habitude",
                  "RISE t'accompagne pour réduire ou arrêter. Tu peux en choisir plusieurs. Personne d'autre ne verra ta réponse.")
            ForEach(AddictionKind.allCases.filter { !alreadyTracked.contains($0) || $0 == .other }) { kind in
                let isSelected = selection.contains(kind)
                Button {
                    if isSelected { selection.removeAll { $0 == kind } } else { selection.append(kind) }
                    Haptics.selection()
                } label: {
                    HStack(spacing: RiseSpacing.m) {
                        CategoryIcon(systemImage: kind.symbol, tint: kind.color.color, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.label).font(.headline).foregroundStyle(RiseColor.ink)
                            Text(kind.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? RiseColor.recovery : RiseColor.inkSecondary)
                    }
                    .padding(RiseSpacing.s + 2)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous)
                        .strokeBorder(isSelected ? RiseColor.recovery : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // MARK: Questions

    private func binding(_ kind: AddictionKind) -> Binding<AddictionAnswers> {
        Binding(
            get: { answers[kind] ?? AddictionAnswers(addiction: kind) },
            set: { answers[kind] = $0 }
        )
    }

    private func questionsStage(_ kind: AddictionKind) -> some View {
        let answer = binding(kind)
        return VStack(alignment: .leading, spacing: RiseSpacing.l) {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: kind.symbol, tint: kind.color.color, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.label).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
                    if selection.count > 1, case .questions(let index) = stage {
                        Text("\(index + 1) sur \(selection.count)").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
            }

            if kind == .other {
                TextField("Nom de l'habitude (ex. cola, sorties…)", text: answer.customName)
                    .padding(RiseSpacing.s + 2)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
            }

            question("1. À quelle fréquence ?") {
                chips(UsageFrequency.allCases, selected: answer.wrappedValue.frequency, label: \.label) { answer.wrappedValue.frequency = $0 }
            }
            question("2. Depuis combien de temps ?") {
                chips(UsageDuration.allCases, selected: answer.wrappedValue.duration, label: \.label) { answer.wrappedValue.duration = $0 }
            }
            if !kind.isFinancial {
                question(kind.momentQuestion) {
                    chips(DayPart.allCases, selected: answer.wrappedValue.moment, label: \.label) { answer.wrappedValue.moment = $0 }
                }
            } else {
            question("3. Combien dépenses-tu ?") {
                VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                    HStack {
                        TextField("0", text: Binding(
                            get: { amountTexts[kind] ?? "" },
                            set: { value in
                                let formatted = MoneyFormatter.formatInput(value, currency: currency)
                                amountTexts[kind] = formatted
                                answer.wrappedValue.amount = MoneyFormatter.parse(formatted, currency: currency) ?? 0
                            }
                        ))
                        .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .accessibilityLabel("Montant dépensé")
                        Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
                    }
                    .padding(RiseSpacing.s + 2)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    Picker("Période", selection: answer.period) {
                        ForEach(SpendingPeriod.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(kind.spendingHint).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    if let frequency = answer.wrappedValue.frequency {
                        let periods = AddictionEstimator.periodsPerYear(answer.wrappedValue.period, frequency: frequency)
                        Text(answer.wrappedValue.period == .day
                             ? "Compté sur les jours où tu en dépenses : environ \(periods) jours par an, d'après ta fréquence."
                             : "Compté sur environ \(periods) semaines par an, d'après ta fréquence.")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
            }
            }
            question("4. Ton objectif ?") {
                chips(Array(RecoveryMode.allCases.reversed()), selected: answer.wrappedValue.mode, label: \.shortLabel) { answer.wrappedValue.mode = $0 }
            }
            if !kind.isFinancial {
                habitGoal(kind, answer: answer)
            }

            if answer.wrappedValue.amount > 0 {
                estimateCard(answer.wrappedValue)
            }
            if kind.needsMedicalAdvice {
                medicalCard
            }
        }
    }

    /// Objectif propre aux habitudes sans argent, avec une photo : RISE le montre quand l'envie arrive.
    private func habitGoal(_ kind: AddictionKind, answer: Binding<AddictionAnswers>) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.s) {
            Text(kind == .eating ? "Ce que tu veux pour ta santé (facultatif)" : "Le projet que tu veux mener à bout (facultatif)")
                .font(.headline).foregroundStyle(RiseColor.ink)
            chips(kind.goalSuggestions, selected: answer.wrappedValue.goalTitle, label: \.self) { answer.wrappedValue.goalTitle = $0 }
            TextField("Ou écris le tien", text: answer.goalTitle)
                .padding(RiseSpacing.s + 2)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                .accessibilityLabel("Mon objectif")
            PhotosPicker(selection: Binding(
                get: { nil },
                set: { item in Task { await loadGoalPhoto(item, for: kind) } }
            ), matching: .images) {
                Label(answer.wrappedValue.goalPhotoData == nil ? "Ajouter une photo de mon objectif" : "Photo ajoutée ✓", systemImage: "photo")
            }
            .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            if kind == .eating {
                Text("RISE parle de santé et d'énergie, jamais d'apparence, et ne te poussera jamais à te priver.")
                    .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }

    private func loadGoalPhoto(_ item: PhotosPickerItem?, for kind: AddictionKind) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        answers[kind, default: AddictionAnswers(addiction: kind)].goalPhotoData = PhotoResizer.jpeg(from: data) ?? data
    }

    private func estimateCard(_ answer: AddictionAnswers) -> some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Ton estimation").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                if answer.duration != nil {
                    row("Déjà dépensé", answer.pastSpending, tint: RiseColor.critical)
                }
                row("Par mois", answer.monthlyCost, tint: RiseColor.ink)
                row("Par an", answer.yearlyCost, tint: RiseColor.ink)
                if answer.mode != nil {
                    Divider()
                    row(answer.mode == .reduce ? "À garder chaque mois (en réduisant de moitié)" : "À garder chaque mois (en arrêtant)", answer.monthlySavingsGoal, tint: RiseColor.positive)
                }
                Text("Ordres de grandeur calculés à partir de tes réponses. Tu pourras les corriger.")
                    .font(.caption).foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }

    private var medicalCard: some View {
        RiseCard {
            Label("Après une consommation fréquente, arrêter d'un coup peut être dangereux (sevrage). Parle-en à un médecin ou un pharmacien : RISE t'accompagne, mais ne remplace pas un professionnel.", systemImage: "cross.case")
                .font(.footnote)
                .foregroundStyle(RiseColor.ink)
        }
    }

    // MARK: Résumé

    private var summaryStage: some View {
        let all = selection.compactMap { answers[$0] }
        let past = all.reduce(Int64(0)) { $0.addingReportingOverflow($1.pastSpending).overflow ? .max : $0 + $1.pastSpending }
        let monthly = all.reduce(Int64(0)) { $0 + $1.monthlySavingsGoal }
        return VStack(alignment: .leading, spacing: RiseSpacing.l) {
            title("Ton point de départ", "Ces chiffres ne sont pas là pour juger, mais pour mesurer ce que tu vas regagner.")
            if all.contains(where: { $0.addiction.isFinancial }) {
            RiseCard(padding: RiseSpacing.l) {
                VStack(alignment: .leading, spacing: RiseSpacing.s) {
                    Text("Déjà dépensé, environ").font(.riseLabel).foregroundStyle(RiseColor.inkSecondary)
                    Text(MoneyFormatter.string(past, currency: currency)).font(.riseHero).foregroundStyle(RiseColor.ink)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Divider()
                    Text("À garder chaque mois avec tes objectifs").font(.riseLabel).foregroundStyle(RiseColor.inkSecondary)
                    Text(MoneyFormatter.string(monthly, currency: currency)).font(.riseAmount).foregroundStyle(RiseColor.positive)
                }
            }
            }
            ForEach(all, id: \.addiction) { answer in
                HStack {
                    CategoryIcon(systemImage: answer.addiction.symbol, tint: answer.addiction.color.color, size: 30)
                    Text(answer.addiction == .other ? answer.customName : answer.addiction.label).foregroundStyle(RiseColor.ink)
                    Spacer()
                    Text(answer.addiction.isFinancial || answer.goalTitle.isEmpty ? (answer.mode?.shortLabel ?? "") : answer.goalTitle)
                        .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                }
            }
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(RiseColor.critical)
            }
        }
    }

    // MARK: Navigation

    private var canContinue: Bool {
        switch stage {
        case .choose: return true
        case .questions(let index): return answers[selection[index]]?.isComplete == true
        case .summary: return true
        }
    }

    private var primaryTitle: String {
        switch stage {
        case .choose: return selection.isEmpty ? (isOnboarding ? "Aucune, continuer" : "Choisis une habitude") : "Continuer"
        case .questions: return "Continuer"
        case .summary: return "Commencer mon parcours"
        }
    }

    /// Ce qu'il manque pour continuer, affiché au-dessus du bouton grisé.
    private var missingHint: String? {
        guard case .questions(let index) = stage else { return nil }
        let kind = selection[index]
        let missing = (answers[kind] ?? AddictionAnswers(addiction: kind)).missingAnswers
        guard !missing.isEmpty else { return nil }
        return "Pour continuer, réponds à : " + missing.joined(separator: ", ") + "."
    }

    private var footer: some View {
        VStack(spacing: RiseSpacing.xs) {
            if let missingHint {
                Text(missingHint)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(RiseColor.warning)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, RiseSpacing.l)
            }
            footerButtons
        }
    }

    private var footerButtons: some View {
        HStack(spacing: RiseSpacing.m) {
            if stage != .choose || !isOnboarding {
                Button(stage == .choose ? "Fermer" : "Retour") { goBack() }
                    .buttonStyle(.riseSecondary)
                    .frame(maxWidth: 120)
            }
            Button(primaryTitle) { goForward() }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .disabled(!canContinue || (stage == .choose && selection.isEmpty && !isOnboarding))
        }
        .padding(RiseSpacing.l)
    }

    private func goBack() {
        switch stage {
        case .choose: dismiss()
        case .questions(let index): stage = index == 0 ? .choose : .questions(index - 1)
        case .summary: stage = .questions(selection.count - 1)
        }
    }

    private func goForward() {
        switch stage {
        case .choose:
            if selection.isEmpty { finish(); return }
            for kind in selection where answers[kind] == nil { answers[kind] = AddictionAnswers(addiction: kind) }
            stage = .questions(0)
        case .questions(let index):
            stage = index + 1 < selection.count ? .questions(index + 1) : .summary
        case .summary:
            save()
        }
    }

    private func save() {
        do {
            for kind in selection {
                if let answer = answers[kind], answer.isComplete {
                    try RecoveryActions.createPlan(answer, in: modelContext)
                }
            }
            Haptics.success()
            finish()
        } catch {
            errorMessage = "L'enregistrement a échoué. Réessaie."
        }
    }

    private func finish() {
        onFinish()
        if !isOnboarding { dismiss() }
    }

    // MARK: Éléments

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            Text(text).font(.largeTitle.weight(.bold)).foregroundStyle(RiseColor.ink)
            Text(subtitle).foregroundStyle(RiseColor.inkSecondary)
        }
    }

    private func question<Content: View>(_ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.s) {
            Text(text).font(.headline).foregroundStyle(RiseColor.ink)
            content()
        }
    }

    private func row(_ label: String, _ amount: Int64, tint: Color) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            Spacer()
            Text(MoneyFormatter.string(amount, currency: currency)).font(.riseAmountRow).foregroundStyle(tint)
        }
    }

    private func chips<T: Hashable>(_ options: [T], selected: T?, label: KeyPath<T, String>, onSelect: @escaping (T) -> Void) -> some View {
        FlowLayout(spacing: RiseSpacing.xs) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selected
                Button {
                    onSelect(option)
                    Haptics.selection()
                } label: {
                    Text(option[keyPath: label])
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

extension RecoveryMode {
    var shortLabel: String {
        switch self {
        case .stop: "Arrêter"
        case .reduce: "Réduire"
        }
    }
}

/// Disposition en lignes qui passent à la ligne (pastilles de réponses).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += lineHeight + spacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += lineHeight + spacing
                x = bounds.minX
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
