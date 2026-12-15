import SwiftData
import SwiftUI

/// Plan Recovery : objectif (réduire ou arrêter), date de départ, limite hebdomadaire, mise habituelle.
struct RecoveryPlanEditor: View {
    let plan: RecoveryPlan?
    /// Bilan du parcours, pour le partager avec une personne de confiance depuis le plan.
    var snapshot: RecoverySnapshot? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var mode: RecoveryMode = .stop
    @State private var startDate = Date.now
    @State private var weeklyLimitText = ""
    @State private var usualBetText = ""
    @State private var personalGoals = ""
    @State private var pastSpendingText = ""
    @State private var isConfirmingStop = false
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Objectif", selection: $mode) {
                        ForEach(RecoveryMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Mon objectif")
                } footer: {
                    Text("Tu peux commencer par réduire puis viser l'arrêt. Tu changes d'objectif quand tu veux.")
                }

                Section {
                    DatePicker("Date de départ", selection: $startDate, in: ...Date.now, displayedComponents: .date)
                    if mode == .reduce {
                        amountRow("Limite par semaine", text: $weeklyLimitText)
                    }
                    amountRow("Montant habituel par fois", text: $usualBetText)
                } footer: {
                    Text("Le montant habituel sert à estimer l'argent gardé quand tu surmontes une envie.")
                }

                Section("Mes raisons et objectifs personnels") {
                    TextField("Ex. offrir des vacances à ma famille, ne plus stresser en fin de mois", text: $personalGoals, axis: .vertical)
                        .lineLimit(3...6)
                }

                if let plan {
                    Section {
                        amountRow("Déjà dépensé avant RISE", text: $pastSpendingText)
                        if plan.monthlyCost > 0 {
                            LabeledContent("Coût estimé par mois", value: MoneyFormatter.string(plan.monthlyCost, currency: currency))
                        }
                    } header: {
                        Text("Mon point de départ")
                    } footer: {
                        Text("Estimation du questionnaire. Corrige-la si tu connais un montant plus juste.")
                    }

                    Section("Aller plus loin") {
                        if let snapshot {
                            NavigationLink { TrustedShareView(snapshot: snapshot, plan: plan) } label: {
                                Label("Partager un bilan", systemImage: "person.2")
                            }
                        }
                        if plan.addiction.hasScreenTimeGuide {
                            NavigationLink { ScreenTimeGuideView() } label: {
                                Label("Bloquer les sites et les applis", systemImage: "hand.raised.slash")
                            }
                        }
                    }

                    Section {
                        Button("Ne plus suivre cette habitude", role: .destructive) { isConfirmingStop = true }
                    } footer: {
                        Text("Les dépenses déjà notées restent dans ton budget.")
                    }
                }
            }
            .confirmationDialog("Ne plus suivre cette habitude ?", isPresented: $isConfirmingStop, titleVisibility: .visible) {
                Button("Ne plus suivre", role: .destructive) {
                    if let plan { modelContext.delete(plan) }
                    try? modelContext.save()
                    dismiss()
                }
            } message: {
                Text("Le compteur, les envies notées et les conseils de cette habitude seront supprimés.")
            }
            .navigationTitle(plan?.displayName ?? "Mon plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save) }
            }
            .onAppear(perform: load)
        }
    }

    private func amountRow(_ title: String, text: Binding<String>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("0", text: text)
                    .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .onChange(of: text.wrappedValue) { _, value in
                        let formatted = MoneyFormatter.formatInput(value, currency: currency)
                        if formatted != value { text.wrappedValue = formatted }
                    }
                Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }

    private func load() {
        guard !didLoad, let plan else { return }
        didLoad = true
        mode = plan.mode
        startDate = plan.startDate
        weeklyLimitText = MoneyFormatter.inputString(plan.weeklyLimit, currency: currency)
        usualBetText = MoneyFormatter.inputString(plan.usualBetAmount, currency: currency)
        personalGoals = plan.personalGoals
        pastSpendingText = MoneyFormatter.inputString(plan.estimatedPastSpending, currency: currency)
    }

    private func save() {
        let target = plan ?? RecoveryPlan()
        target.mode = mode
        target.startDate = startDate
        target.weeklyLimit = mode == .reduce ? (MoneyFormatter.parse(weeklyLimitText, currency: currency) ?? 0) : 0
        target.usualBetAmount = MoneyFormatter.parse(usualBetText, currency: currency) ?? 0
        target.personalGoals = personalGoals.trimmingCharacters(in: .whitespacesAndNewlines)
        if plan != nil { target.estimatedPastSpending = MoneyFormatter.parse(pastSpendingText, currency: currency) ?? 0 }
        if plan == nil { modelContext.insert(target) }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}
