import SwiftData
import SwiftUI

/// Premier lancement en trois écrans : bienvenue (prénom et monnaie), budget de départ, habitude à suivre.
/// Les rappels et Face ID sont proposés plus tard sur l'accueil, après la première opération.
/// Tout reste modifiable ensuite dans Paramètres.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.currencyCode) private var currencyCode = Currency.default.code
    @AppStorage(SettingsKey.plannedMonthlyIncome) private var plannedIncome = 0
    @AppStorage(SettingsKey.onboardingCompleted) private var onboardingCompleted = false

    enum Step: Int, CaseIterable { case welcome, budget, habits }
    enum BudgetChoice { case example, blank }

    @State private var step: Step = .welcome
    @State private var budgetChoice: BudgetChoice = .blank
    @State private var incomeText = ""

    private var currency: Currency { Currency.with(code: currencyCode) }

    var body: some View {
        if step == .habits {
            AddictionSetupView(isOnboarding: true) { Task { await finish() } }
                .transition(.opacity)
        } else {
            mainFlow
        }
    }

    private var mainFlow: some View {
        VStack(spacing: 0) {
            if step != .welcome {
                ProgressView(value: Double(step.rawValue), total: Double(Step.allCases.count - 1))
                    .tint(RiseColor.accent)
                    .padding(.horizontal, RiseSpacing.l)
                    .padding(.top, RiseSpacing.m)
            }
            ScrollView {
                Group {
                    switch step {
                    case .welcome: welcome
                    case .budget: budget
                    case .habits: EmptyView()
                    }
                }
                .padding(RiseSpacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(RiseColor.background.ignoresSafeArea())
        .animation(.snappy, value: step)
    }

    // MARK: Étapes

    private var welcome: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.l) {
            Spacer(minLength: 24)
            Text("RISE")
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(RiseColor.accent)
            Text("Your money. Your habits. Your future.")
                .font(.title3.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                bullet("chart.pie.fill", RiseColor.accent, "Suis tes dépenses et ton budget du mois.")
                bullet("leaf.fill", RiseColor.recovery, "Réduis ou arrête une habitude qui te coûte (paris, alcool, tabac…).")
                bullet("lock.iphone", RiseColor.inkSecondary, "Tout reste sur ton iPhone. Aucun compte, aucun serveur.")
            }
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                TextField("Ton prénom (facultatif)", text: $userName)
                    .textContentType(.givenName)
                    .padding()
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ta monnaie").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    Picker("Monnaie", selection: $currencyCode) {
                        ForEach(Currency.all) { Text($0.name).tag($0.code) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, RiseSpacing.xs)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
            }
        }
    }

    private var budget: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.l) {
            title("Ton budget de départ", "Tu pourras tout ajuster ensuite, catégorie par catégorie.")
            choiceCard(.example, icon: "list.bullet.rectangle.portrait", title: "Partir d'un exemple",
                       detail: "Budgets types (alimentation, transport, loyer mis de côté chaque mois…) à adapter. Montants pensés en FCFA.")
            choiceCard(.blank, icon: "square.dashed", title: "Partir de zéro",
                       detail: "Aucune catégorie budgétée : tu définis tes montants toi-même.")
            if budgetChoice == .blank {
                VStack(alignment: .leading, spacing: RiseSpacing.s) {
                    Text("Revenu mensuel prévu (facultatif)").font(.riseCardTitle)
                    HStack {
                        TextField("0", text: $incomeText)
                            .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                            .monospacedDigit()
                            .onChange(of: incomeText) { _, value in
                                let formatted = MoneyFormatter.formatInput(value, currency: currency)
                                if formatted != value { incomeText = formatted }
                            }
                        Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
                    }
                    .padding()
                    .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                }
            }
        }
    }

    // MARK: Navigation

    private var footer: some View {
        HStack(spacing: RiseSpacing.m) {
            if step != .welcome {
                Button("Retour") { step = Step(rawValue: step.rawValue - 1) ?? .welcome }
                    .buttonStyle(.riseSecondary)
                    .frame(maxWidth: 120)
            }
            Button(step == .welcome ? "Commencer" : "Continuer") {
                step = Step(rawValue: step.rawValue + 1) ?? .habits
            }
            .buttonStyle(.risePrimary)
        }
        .padding(RiseSpacing.l)
    }

    private func finish() async {
        do {
            try SeedDataService.seedCategoriesIfNeeded(in: modelContext)
            switch budgetChoice {
            case .example:
                try SeedDataService.applyExampleBudget(in: modelContext, currency: currency)
            case .blank:
                plannedIncome = Int(MoneyFormatter.parse(incomeText, currency: currency) ?? 0)
            }
            try SeedDataService.addDefaultAlertRuleIfNeeded(in: modelContext, currency: currency)
            try modelContext.save()
        } catch {
            // Le budget reste définissable dans Paramètres : on ne bloque pas l'arrivée dans l'app.
            print("Onboarding : budget de départ non créé (\(error))")
        }
        Haptics.success()
        onboardingCompleted = true
    }

    // MARK: Éléments

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            Text(text).font(.largeTitle.weight(.bold)).foregroundStyle(RiseColor.ink)
            Text(subtitle).foregroundStyle(RiseColor.inkSecondary)
        }
    }

    private func bullet(_ icon: String, _ tint: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: RiseSpacing.m) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 28)
            Text(text).foregroundStyle(RiseColor.ink)
        }
        .font(.body)
    }

    private func choiceCard(_ choice: BudgetChoice, icon: String, title: String, detail: String) -> some View {
        Button { budgetChoice = choice } label: {
            HStack(alignment: .top, spacing: RiseSpacing.m) {
                Image(systemName: icon).font(.title2).foregroundStyle(RiseColor.accent).frame(width: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(RiseColor.ink)
                    Text(detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: budgetChoice == choice ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(budgetChoice == choice ? RiseColor.accent : RiseColor.inkSecondary)
                    .font(.title3)
            }
            .padding()
            .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous)
                .strokeBorder(budgetChoice == choice ? RiseColor.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    OnboardingView()
        .modelContainer(try! ModelContainerFactory.makeInMemory())
}
