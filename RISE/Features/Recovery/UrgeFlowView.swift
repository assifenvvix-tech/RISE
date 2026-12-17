import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// « L'envie me prend » : le mode SOS d'une habitude.
/// 1. RISE montre l'objectif (le rêve, ou l'objectif propre à l'habitude), les conséquences concrètes de l'acte
///    et l'exercice qui convient le mieux à ce moment ; toute la boîte à outils reste accessible.
/// 2. La personne fait l'exercice, puis dit s'il l'a aidée : RISE s'en souvient pour la prochaine fois.
/// 3. Elle dit si elle a tenu bon ou craqué. Une rechute s'enregistre sans honte : la meilleure série reste,
///    et RISE propose d'ajuster le plan (« si… alors… ») pour la prochaine fois.
struct UrgeFlowView: View {
    let plan: RecoveryPlan

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query private var goals: [SavingsGoal]
    @Query(sort: \UrgeLog.date, order: .reverse) private var allUrges: [UrgeLog]
    @Query private var entries: [LedgerEntry]
    @AppStorage(SettingsKey.trustedContactName) private var partnerName = ""
    @AppStorage(SettingsKey.trustedContactDetail) private var partnerDetail = ""
    @AppStorage(SettingsKey.userName) private var userName = ""

    private enum Step: Equatable { case sos, exercise(UrgeExercise), helped, outcome, done }

    @State private var step: Step = .sos
    @State private var exercise: UrgeExercise?
    @State private var exerciseCompleted = false
    @State private var helped = 0
    @State private var mood: Mood?
    @State private var avoidedText = ""
    @State private var betText = ""
    @State private var outcome: UrgeOutcome?
    @State private var isNotingSlip = false
    @State private var trigger = ""
    @State private var note = ""
    @State private var alternative = ""
    @State private var ifThenDraft = ""
    @State private var isSpendingTalk = false
    @State private var longestBefore = 0
    /// Fin du blocage des applis et sites déclenché par l'envie (Temps d'écran), si actif.
    @State private var blockedUntil: Date?
    @State private var keptAmount: Int64 = 0
    @State private var isPuttingAside = false
    @State private var putAsideDone = false

    private let now = Date.now
    private var moment: DayPart { DayPart(hour: Calendar.rise.component(.hour, from: now)) }
    private var addiction: AddictionKind { plan.addiction }

    private var snapshot: RecoverySnapshot {
        SnapshotBuilder().recovery(entries: entries, urges: allUrges, plan: plan, now: now)
    }

    private var orderedExercises: [UrgeExercise] {
        let history = allUrges
            .filter { $0.plan?.uuid == plan.uuid }
            .compactMap { urge in UrgeExercise(rawValue: urge.exerciseRaw).map { ExerciseRecommender.Past(exercise: $0, helped: urge.exerciseHelped) } }
        return ExerciseRecommender.ordered(for: addiction, at: moment, history: history, level: plan.level)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RiseSpacing.l) {
                    switch step {
                    case .sos: sosStep
                    case .exercise(let exercise): exerciseStep(exercise)
                    case .helped: helpedStep
                    case .outcome: outcomeStep
                    case .done: doneStep
                    }
                }
                .padding(RiseSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(RiseColor.background)
            .navigationTitle(step == .done ? "" : "L'envie me prend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .done ? "Fermer" : "Quitter") { dismiss() }
                }
            }
            // La discussion avec RISE enregistre elle-même la décision : on referme ensuite le mode SOS.
            .sheet(isPresented: $isSpendingTalk, onDismiss: { dismiss() }) {
                SpendingUrgeView()
            }
        }
        .onAppear {
            longestBefore = snapshot.longestStreak
            if ifThenDraft.isEmpty { ifThenDraft = plan.ifThenPlan }
            // « L'envie me prend » déclenche le blocage choisi dans Recovery > Bloquer applis et sites.
            blockedUntil = ScreenTimeBlocker.shared.blockForUrge(addictions: [addiction])
        }
        .sheet(isPresented: $isPuttingAside) {
            PutAsideSheet(initialAmount: keptAmount, source: .urge, note: plan.displayName) { putAsideDone = true; keptAmount = 0 }
        }
    }

    // MARK: 1. SOS

    private var sosStep: some View {
        let ordered = orderedExercises
        let first = ordered.first ?? .breathing
        return VStack(alignment: .leading, spacing: RiseSpacing.m) {
            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                Text(userName.isEmpty ? "Je suis là." : "Je suis là, \(userName).")
                    .font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
                Text("\(addiction.urgeTitle) : elle va monter, puis redescendre. On la traverse ensemble.")
                    .font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            }

            streakLine
            if let blockedUntil {
                Label("Applis et sites bloqués jusqu'à \(blockedUntil.formatted(date: .omitted, time: .shortened)).", systemImage: "hand.raised.slash.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(RiseColor.recovery)
            }
            goalCard
            consequencesCard

            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Text("Je te propose").font(.headline).foregroundStyle(RiseColor.ink)
                Button { start(first) } label: {
                    HStack(alignment: .top, spacing: RiseSpacing.s) {
                        CategoryIcon(systemImage: first.symbol, tint: RiseColor.onTint, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(first.title).font(.headline)
                            Text(first.detail).font(.footnote).opacity(0.9).fixedSize(horizontal: false, vertical: true)
                            Text(reason(for: first)).font(.caption.weight(.semibold)).opacity(0.85)
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(RiseColor.onTint)
                    .padding(RiseSpacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RiseColor.recovery, in: RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Commencer : \(first.title)")
            }

            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Text("Ou choisis dans ta boîte à outils").font(.headline).foregroundStyle(RiseColor.ink)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: RiseSpacing.s), GridItem(.flexible())], spacing: RiseSpacing.s) {
                    ForEach(ordered.dropFirst()) { item in
                        Button { start(item) } label: {
                            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                                Image(systemName: item.symbol).font(.title3).foregroundStyle(RiseColor.recovery)
                                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
                                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(RiseSpacing.s)
                            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
                            .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.title)
                    }
                }
            }

            if addiction == .eating { eatingSafetyNote }

            Button {
                advance(to: .outcome)
            } label: {
                Label("L'envie est passée", systemImage: "checkmark.circle")
            }
            .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    private var streakLine: some View {
        let summary = snapshot.summary
        let toNext = max(summary.nextMilestone - summary.daysWithoutBet, 0)
        return HStack(spacing: RiseSpacing.s) {
            Image(systemName: "flame.fill").foregroundStyle(RiseColor.gold)
            Text(summary.daysWithoutBet > 0
                 ? "\(summary.daysWithoutBet) jour\(summary.daysWithoutBet > 1 ? "s" : "") \(addiction.withoutLabel.lowercased()). Palier de \(summary.nextMilestone) jours dans \(toNext) jour\(toNext > 1 ? "s" : "")."
                 : "Aujourd'hui peut être ton premier jour. Le premier palier, c'est demain.")
                .font(.subheadline.weight(.medium)).foregroundStyle(RiseColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(RiseSpacing.s + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// L'objectif à garder en tête : le rêve pour les habitudes qui coûtent de l'argent, l'objectif propre sinon.
    @ViewBuilder
    private var goalCard: some View {
        if !addiction.isFinancial {
            HabitGoalCard(title: plan.goalTitle.isEmpty ? nil : plan.goalTitle, photoData: plan.goalPhotoData, addiction: addiction)
        } else if let dream = goals.first(where: { $0.isLifeGoal && !$0.isArchived }) {
            let saved = SnapshotBuilder().goalSaved(dream)
            LifeGoalCard(item: LifeGoalItem(id: dream.uuid, name: dream.name, systemImage: dream.symbolName, saved: saved,
                                            target: dream.targetAmount, targetDate: dream.targetDate, photoData: dream.photoData),
                         line: nil)
        }
    }

    private var consequencesCard: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Text("Si tu cèdes maintenant").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                ForEach(addiction.consequences(at: moment), id: \.self) { line in
                    Label(line, systemImage: "arrow.turn.down.right")
                        .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if addiction.isFinancial, plan.monthlyCost > 0 {
                    Label("Au rythme d'avant, cette habitude te coûtait \(MoneyFormatter.string(plan.monthlyCost, currency: currency)) par mois.", systemImage: "banknote")
                        .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var eatingSafetyNote: some View {
        Text("RISE ne te demandera jamais de te priver. Si tu manges souvent sans pouvoir t'arrêter, ou si tu te prives fortement ensuite, parles-en à un médecin : c'est fréquent, et ça se soigne.")
            .font(.caption).foregroundStyle(RiseColor.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func reason(for exercise: UrgeExercise) -> String {
        let helpedBefore = allUrges.contains { $0.plan?.uuid == plan.uuid && $0.exerciseRaw == exercise.rawValue && $0.exerciseHelped > 0 }
        if helpedBefore { return "Ça t'a déjà aidé" }
        return moment == .night ? "Calme, adapté à la nuit" : "Adapté à \(addiction.label.lowercased())"
    }

    // MARK: 2. Exercice

    @ViewBuilder
    private func exerciseStep(_ exercise: UrgeExercise) -> some View {
        switch exercise {
        case .breathing:
            BreathingPauseView(duration: 120, title: "Respire 2 minutes") { completed in finishExercise(completed: completed) }
                .frame(maxWidth: .infinity)
        case .urgeSurfing, .physicalChallenge, .fiveMinutes, .pomodoro, .glassOfWater, .wait10:
            ExerciseTimerView(exercise: exercise, prompts: Self.timerPrompts(exercise, addiction: addiction)) { completed in
                finishExercise(completed: completed)
            }
        case .grounding:
            GroundingView { finishExercise(completed: true) }
        case .futureLetter:
            writingExercise(exercise, prompt: "Cher moi dans un an,\nCe soir, j'ai tenu bon parce que…", text: $note, label: "Ma lettre")
        case .prosCons:
            prosConsExercise
        case .replacement:
            replacementExercise
        case .ifThen:
            writingExercise(exercise, prompt: "Si … (ce qui déclenche l'envie), alors je … (ce que je fais à la place).", text: $ifThenDraft, label: "Mon plan si alors")
        case .triggerJournal:
            triggerExercise
        case .callPartner:
            partnerExercise
        case .wait24h:
            exerciseHeader(exercise)
            Button("Parler de la dépense avec RISE") {
                self.exercise = exercise
                exerciseCompleted = true
                isSpendingTalk = true
            }
            .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        case .splitTask:
            SplitTaskView { finishExercise(completed: true) }
        case .hungerCheck:
            HungerCheckView { finishExercise(completed: true) }
        }
    }

    private func exerciseHeader(_ exercise: UrgeExercise) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            Label(exercise.title, systemImage: exercise.symbol).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
            Text(exercise.detail).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func writingExercise(_ exercise: UrgeExercise, prompt: String, text: Binding<String>, label: String) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            exerciseHeader(exercise)
            Text(prompt).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            TextEditor(text: text)
                .frame(minHeight: 160)
                .padding(RiseSpacing.xs)
                .scrollContentBackground(.hidden)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                .accessibilityLabel(label)
            Button("C'est fait") {
                if exercise == .ifThen {
                    plan.ifThenPlan = ifThenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                } else if exercise == .futureLetter, !note.isEmpty {
                    note = "Lettre à mon moi futur : " + note
                }
                finishExercise(completed: !text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    @State private var pros = ""
    @State private var cons = ""

    private var prosConsExercise: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            exerciseHeader(.prosCons)
            balanceField("Ce que l'envie m'apporte maintenant", text: $pros)
            balanceField("Ce qu'elle me coûtera ensuite", text: $cons)
            Text("Regarde les deux côtés : ce qui dure le plus longtemps pèse le plus.")
                .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            Button("J'ai pesé le pour et le contre") {
                note = "Pour : \(pros)\nContre : \(cons)"
                finishExercise(completed: !cons.isEmpty)
            }
            .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    private func balanceField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
            TextField(title, text: text, axis: .vertical)
                .lineLimit(2...5)
                .padding(RiseSpacing.s)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                .accessibilityLabel(title)
        }
    }

    @State private var isEditingActivities = false
    @State private var activitiesDraft = ""

    private var replacementExercise: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            exerciseHeader(.replacement)
            ForEach(plan.replacementList, id: \.self) { activity in
                Button {
                    alternative = activity
                    finishExercise(completed: true)
                } label: {
                    HStack {
                        Text(activity).foregroundStyle(RiseColor.ink)
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill").foregroundStyle(RiseColor.recovery)
                    }
                    .padding(RiseSpacing.s + 2)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if isEditingActivities {
                Text("Une activité par ligne : ce qui marche pour toi.").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                TextEditor(text: $activitiesDraft)
                    .frame(minHeight: 120)
                    .padding(RiseSpacing.xs)
                    .scrollContentBackground(.hidden)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    .accessibilityLabel("Mes activités")
                Button("Enregistrer ma liste") {
                    plan.replacementActivities = activitiesDraft
                    try? modelContext.save()
                    isEditingActivities = false
                }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            } else {
                Button("Modifier ma liste") {
                    activitiesDraft = plan.replacementList.joined(separator: "\n")
                    isEditingActivities = true
                }
                .font(.subheadline)
                .tint(RiseColor.recovery)
            }
        }
    }

    private var triggerExercise: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            exerciseHeader(.triggerJournal)
            balanceField("Que s'est-il passé juste avant ?", text: $trigger)
            moodChips
            Text("RISE garde ces notes sur ton iPhone pour repérer tes moments à risque.")
                .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            Button("C'est noté") { finishExercise(completed: !trigger.isEmpty) }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    private var partnerExercise: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            exerciseHeader(.callPartner)
            if let url = Self.phoneURL(partnerDetail) {
                Link(destination: url) {
                    Label("Appeler \(partnerName.isEmpty ? "mon partenaire" : partnerName)", systemImage: "phone.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .simultaneousGesture(TapGesture().onEnded { exerciseCompleted = true })
            } else {
                Text("Tu n'as pas encore de partenaire de confiance avec un numéro. Ajoute-le dans Paramètres > Personne de confiance. En attendant, appelle un proche que tu apprécies.")
                    .font(.subheadline).foregroundStyle(RiseColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("J'ai fini") { finishExercise(completed: exerciseCompleted) }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
        }
    }

    /// Numéro composable à partir du contact saisi (chiffres et « + » seulement), nil sinon.
    nonisolated static func phoneURL(_ detail: String) -> URL? {
        let digits = detail.filter { $0.isNumber || $0 == "+" }
        guard digits.filter(\.isNumber).count >= 6 else { return nil }
        return URL(string: "tel:\(digits)")
    }

    nonisolated static func timerPrompts(_ exercise: UrgeExercise, addiction: AddictionKind) -> [String] {
        switch exercise {
        case .urgeSurfing:
            ["Où sens-tu l'envie dans ton corps ? Poitrine, ventre, mains ?", "Observe-la comme une vague. Tu n'as rien à faire, juste regarder.",
             "Elle monte peut-être encore. C'est normal : une vague a un sommet.", "Respire lentement. Note si elle a changé de force.",
             "Elle commence à redescendre. Tu es en train de la surfer."]
        case .physicalChallenge:
            ["20 squats, à ton rythme.", "30 secondes de gainage.", "Monte et descends les escaliers, ou marche vite sur place.", "Étire-toi, bras vers le ciel."]
        case .fiveMinutes:
            ["Ouvre seulement le bon fichier ou le bon cahier.", "Fais la plus petite action possible.", "Si tu veux arrêter après 5 minutes, tu as le droit. Souvent, on continue."]
        case .pomodoro:
            ["Téléphone loin de toi, notifications coupées.", "Une seule tâche à la fois.", "Si une idée te distrait, note-la et reviens."]
        case .glassOfWater:
            ["Bois un grand verre d'eau, lentement.", "Attends : la soif se fait souvent passer pour de la faim.", "Comment se sent ton ventre maintenant ?"]
        case .wait10:
            ["Change de pièce, éloigne-toi de la cuisine.", "Occupe tes mains : range, écris, appelle quelqu'un.", "Dans 10 minutes, si tu as vraiment faim, mange un vrai repas simple."]
        default: []
        }
    }

    // MARK: 3. Ça a aidé ?

    private var helpedStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            Text("Cet exercice t'a aidé ?").font(.title2.weight(.semibold)).foregroundStyle(RiseColor.ink)
            Text("RISE s'en souvient pour te proposer d'abord ce qui marche pour toi.")
                .font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            Button("Oui, ça m'a aidé") { helped = 1; advance(to: .outcome) }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
            Button("Un peu") { helped = 0; advance(to: .outcome) }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            Button("Pas vraiment") { helped = -1; advance(to: .outcome) }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            Button("Essayer un autre exercice") { advance(to: .sos) }
                .font(.subheadline).frame(maxWidth: .infinity).tint(RiseColor.recovery)
        }
    }

    // MARK: 4. Issue

    private var outcomeStep: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                Text("Où en est l'envie ?").font(.title2.weight(.semibold)).foregroundStyle(RiseColor.ink)
                Text("Réponds honnêtement : il n'y a pas de mauvaise réponse.").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            }

            moodChips

            if !isNotingSlip {
                if addiction.isFinancial {
                    amountRow(title: "Somme que je garde", text: $avoidedText)
                }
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
                    Label(addiction.gaveInLabel, systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            } else {
                if addiction.isFinancial {
                    amountRow(title: addiction.spendingNoun == "Mises" ? "Montant misé" : "Montant dépensé", text: $betText)
                }
                Text("Ce n'est pas un échec. Le noter t'aide à comprendre ce qui se passe, et ta meilleure série reste acquise.")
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
        }
        .onAppear {
            if avoidedText.isEmpty, plan.usualBetAmount > 0, addiction.isFinancial {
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

    // MARK: 5. Fin

    private var doneStep: some View {
        VStack(spacing: RiseSpacing.m) {
            Image(systemName: outcome == .resisted ? "checkmark.seal.fill" : "arrow.clockwise.heart.fill")
                .font(.system(size: 64))
                .foregroundStyle(RiseColor.recovery)
                .padding(.top, RiseSpacing.xl)
            Text(outcome == .resisted ? "Bravo, tu as tenu bon." : "Merci de l'avoir noté.")
                .font(.title2.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            Text(outcome == .resisted
                 ? "Chaque envie surmontée renforce ta capacité à dire non. Tu te rapproches de ce qui compte pour toi."
                 : "Un écart n'efface pas tes progrès. Ta meilleure série (\(longestBefore) jour\(longestBefore > 1 ? "s" : "")) reste acquise, et le compteur repart dès maintenant.")
                .font(.body)
                .foregroundStyle(RiseColor.inkSecondary)
                .multilineTextAlignment(.center)

            if outcome == .resisted, keptAmount > 0, !putAsideDone {
                Button {
                    isPuttingAside = true
                } label: {
                    Label("Mettre \(MoneyFormatter.string(keptAmount, currency: currency)) à l'abri dans mon coffre", systemImage: "lock.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.gold))
            } else if putAsideDone {
                Label("Somme mise à l'abri dans ton coffre.", systemImage: "lock.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(RiseColor.gold)
            }
            if outcome == .bet { adjustPlanCard }
            if outcome == .bet, addiction == .eating { eatingSafetyNote }

            Button("Fermer") { dismiss() }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .padding(.top, RiseSpacing.m)
        }
        .frame(maxWidth: .infinity)
    }

    /// Rechute : RISE propose d'ajuster le plan pour la prochaine fois, au lieu de juger.
    private var adjustPlanCard: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Ajustons ton plan").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                Text("La prochaine fois que ça arrive, que feras-tu à la place ? Écris-le maintenant, RISE te le rappellera.")
                    .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("Si …, alors je …", text: $ifThenDraft, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(RiseSpacing.s)
                    .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    .accessibilityLabel("Mon plan si alors")
                Button("Enregistrer mon plan") {
                    plan.ifThenPlan = ifThenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    try? modelContext.save()
                    Haptics.success()
                }
                .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
                .disabled(ifThenDraft.trimmingCharacters(in: .whitespaces).isEmpty || ifThenDraft == plan.ifThenPlan)
            }
        }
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

    private func start(_ exercise: UrgeExercise) {
        self.exercise = exercise
        exerciseCompleted = false
        advance(to: .exercise(exercise))
    }

    private func finishExercise(completed: Bool) {
        exerciseCompleted = completed
        advance(to: .helped)
    }

    private func advance(to next: Step) {
        withAnimation(.snappy) { step = next }
    }

    private func save() {
        guard let outcome else { return }
        let avoided = outcome == .resisted && addiction.isFinancial ? (MoneyFormatter.parse(avoidedText, currency: currency) ?? 0) : 0
        let urge = UrgeLog(
            intensity: 3, mood: mood ?? .calm, trigger: trigger, pauseCompleted: exerciseCompleted,
            alternative: alternative, outcome: outcome, avoidedAmount: avoided, note: note
        )
        urge.exerciseRaw = exercise?.rawValue ?? ""
        keptAmount = avoided
        urge.exerciseHelped = exercise == nil ? 0 : helped
        modelContext.insert(urge)
        urge.plan = plan
        if outcome == .bet, addiction.isFinancial, let amount = MoneyFormatter.parse(betText, currency: currency), amount > 0 {
            modelContext.insert(LedgerEntry(amount: amount, kind: .expense, title: plan.displayName, category: plan.category))
        }
        if exercise == .ifThen { plan.ifThenPlan = ifThenDraft.trimmingCharacters(in: .whitespacesAndNewlines) }
        try? modelContext.save()
        Haptics.success()
        advance(to: .done)
    }
}

// MARK: - Exercices

/// Objectif propre à une habitude sans argent (forme, projet), avec sa photo.
struct HabitGoalCard: View {
    var title: String?
    var photoData: Data?
    var addiction: AddictionKind

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(height: 150).frame(maxWidth: .infinity).clipped()
                    .overlay(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom))
            } else {
                LinearGradient(colors: [RiseColor.recovery, RiseColor.recovery.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 100)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: addiction.symbol).font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.35)).padding(RiseSpacing.m)
                    }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Mon objectif").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                Text(title ?? "Ce que tu veux vraiment, plus fort que l'envie").font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
            }
            .padding(RiseSpacing.m)
        }
        .clipShape(RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Minuteur d'exercice avec des consignes qui défilent. Il se fonde sur l'heure de fin :
/// il reste juste si l'iPhone se verrouille pendant l'exercice.
struct ExerciseTimerView: View {
    let exercise: UrgeExercise
    var prompts: [String] = []
    let onFinished: (_ completed: Bool) -> Void

    @State private var endDate: Date?
    @State private var remaining = 0

    private var total: Int { exercise.timerSeconds ?? 60 }

    var body: some View {
        VStack(spacing: RiseSpacing.l) {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Label(exercise.title, systemImage: exercise.symbol).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
                Text(exercise.detail).font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ProgressRing(progress: endDate == nil ? 0 : 1 - Double(remaining) / Double(total), tint: RiseColor.recovery, lineWidth: 12) {
                Text(Self.clock(endDate == nil ? total : remaining))
                    .font(.riseHero).monospacedDigit()
                    .foregroundStyle(RiseColor.ink)
                    .contentTransition(.numericText(countsDown: true))
            }
            .frame(width: 200, height: 200)
            .accessibilityLabel("Temps restant : \(Self.clock(endDate == nil ? total : remaining))")

            if !prompts.isEmpty {
                let elapsed = total - remaining
                let index = endDate == nil ? 0 : min(elapsed * prompts.count / max(total, 1), prompts.count - 1)
                Text(prompts[index])
                    .font(.headline).foregroundStyle(RiseColor.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .id(index)
                    .transition(.opacity)
            }

            if endDate == nil {
                Button("Démarrer") {
                    endDate = .now.addingTimeInterval(TimeInterval(total))
                    remaining = total
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
            } else {
                Button(remaining > 0 ? "L'envie est retombée, j'arrête" : "Continuer") { onFinished(remaining == 0) }
                    .buttonStyle(RiseSecondaryButtonStyle(tint: RiseColor.recovery))
            }
        }
        .task(id: endDate) {
            guard let endDate else { return }
            while !Task.isCancelled {
                let left = max(Int(endDate.timeIntervalSinceNow.rounded(.up)), 0)
                withAnimation { remaining = left }
                if left == 0 { Haptics.success(); break }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    nonisolated static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// Ancrage 5-4-3-2-1 : on revient dans l'instant avec ses cinq sens, une consigne à la fois.
struct GroundingView: View {
    let onFinished: () -> Void
    @State private var index = 0

    static let steps: [(count: Int, text: String, symbol: String)] = [
        (5, "Nomme 5 choses que tu vois autour de toi.", "eye"),
        (4, "Touche 4 choses et sens leur texture.", "hand.point.up.left"),
        (3, "Écoute 3 sons, proches ou lointains.", "ear"),
        (2, "Repère 2 odeurs.", "nose"),
        (1, "Remarque 1 goût dans ta bouche, ou bois une gorgée d'eau.", "mouth"),
    ]

    var body: some View {
        let step = Self.steps[index]
        VStack(spacing: RiseSpacing.l) {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Label(UrgeExercise.grounding.title, systemImage: UrgeExercise.grounding.symbol).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
                Text("Prends ton temps pour chaque étape.").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(step.count)").font(.system(size: 72, weight: .bold, design: .rounded)).foregroundStyle(RiseColor.recovery)
            Label(step.text, systemImage: step.symbol)
                .font(.title3.weight(.semibold)).foregroundStyle(RiseColor.ink)
                .multilineTextAlignment(.center)
                .id(index).transition(.opacity)
            Button(index < Self.steps.count - 1 ? "Suivant" : "J'ai terminé") {
                if index < Self.steps.count - 1 { withAnimation { index += 1 } } else { onFinished() }
            }
            .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
        }
    }
}

/// Découper la tâche : trois petits morceaux, et on commence par le premier.
struct SplitTaskView: View {
    let onFinished: () -> Void
    @State private var parts = ["", "", ""]

    var body: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            Label(UrgeExercise.splitTask.title, systemImage: UrgeExercise.splitTask.symbol).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
            Text("Une grosse tâche fait peur. Trois petites, non. Chaque morceau doit prendre moins de 15 minutes.")
                .font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
            ForEach(0..<3, id: \.self) { index in
                TextField("Morceau \(index + 1)", text: $parts[index])
                    .padding(RiseSpacing.s)
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    .accessibilityLabel("Morceau \(index + 1)")
            }
            if !parts[0].trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Maintenant, fais seulement : « \(parts[0]) ».").font(.headline).foregroundStyle(RiseColor.recovery)
            }
            Button("Je commence le premier morceau") { onFinished() }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .disabled(parts[0].trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}

/// Vraie faim ou faim émotionnelle : quatre questions, et une réponse sans jugement.
/// Si c'est la vraie faim, RISE conseille de manger un vrai repas : jamais de privation.
struct HungerCheckView: View {
    let onFinished: () -> Void
    @State private var answers: [Bool?] = [nil, nil, nil, nil]

    static let questions = [
        "Ton dernier repas date de plus de 3 heures ?",
        "Ton ventre gargouille, ou tu te sens faible ?",
        "Un aliment simple (pain, fruit, œufs) te conviendrait ?",
        "L'envie est arrivée d'un coup, avec une émotion (stress, ennui, tristesse) ?",
    ]

    /// Vrai si les réponses montrent une faim physique.
    nonisolated static func isPhysicalHunger(_ answers: [Bool]) -> Bool {
        guard answers.count == 4 else { return false }
        let physical = answers[0...2].filter { $0 }.count
        return physical >= 2 && !answers[3]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.m) {
            Label(UrgeExercise.hungerCheck.title, systemImage: UrgeExercise.hungerCheck.symbol).font(.title2.weight(.bold)).foregroundStyle(RiseColor.ink)
            ForEach(0..<4, id: \.self) { index in
                VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                    Text(Self.questions[index]).font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
                    Picker(Self.questions[index], selection: $answers[index]) {
                        Text("Oui").tag(Bool?.some(true))
                        Text("Non").tag(Bool?.some(false))
                    }
                    .pickerStyle(.segmented)
                }
            }
            if !answers.contains(where: { $0 == nil }) {
                let physical = Self.isPhysicalHunger(answers.compactMap { $0 })
                RiseCard {
                    Text(physical
                         ? "Ton corps a sans doute vraiment faim. Mange un vrai repas simple, assis, sans culpabilité : bien manger fait partie de ton objectif."
                         : "Ça ressemble plutôt à une faim émotionnelle. Manger ne calmera pas l'émotion. Essaie un autre exercice, ou parle à quelqu'un.")
                        .font(.subheadline).foregroundStyle(RiseColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Continuer") { onFinished() }
                    .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
            }
        }
    }
}
