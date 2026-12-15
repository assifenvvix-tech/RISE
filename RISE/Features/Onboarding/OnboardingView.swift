import SwiftData
import SwiftUI

/// Premier lancement : bienvenue, prénom et devise, budget de départ, protection et rappels.
/// Tout reste modifiable ensuite dans Paramètres.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.currencyCode) private var currencyCode = Currency.default.code
    @AppStorage(SettingsKey.plannedMonthlyIncome) private var plannedIncome = 0
    @AppStorage(SettingsKey.biometricLockEnabled) private var lockEnabled = false
    @AppStorage(SettingsKey.onboardingCompleted) private var onboardingCompleted = false

    enum Step: Int, CaseIterable { case welcome, profile, budget, habits, protection }
    enum BudgetChoice { case example, blank }

    @State private var step: Step = .welcome
    @State private var budgetChoice: BudgetChoice = .blank
    @State private var incomeText = ""
    @State private var wantsNotifications = true
    @State private var errorMessage: String?

    private var currency: Currency { Currency.with(code: currencyCode) }

    var body: some View {
        if step == .habits {
            AddictionSetupView(isOnboarding: true) { step = .protection }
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
                    case .profile: profile
                    case .budget: budget
                    case .protection: protection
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
            Spacer(minLength: 60)
            Text("RISE")
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(RiseColor.accent)
            Text("Your money. Your habits. Your future.")
                .font(.title3.weight(.semibold))
                .foregroundStyle(RiseColor.ink)
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                bullet("chart.pie.fill", RiseColor.accent, "Suis tes dépenses et ton budget du mois, simplement.")
                bullet("shield.lefthalf.filled", RiseColor.gold, "Mets de côté pour le loyer et les grosses échéances.")
                bullet("leaf.fill", RiseColor.recovery, "Réduis ou arrête une habitude qui te coûte (paris, alcool, tabac…), à ton rythme.")
                bullet("lock.iphone", RiseColor.inkSecondary, "Tout reste sur ton iPhone. Aucun compte, aucun serveur.")
            }
            .padding(.top, RiseSpacing.m)
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.l) {
            title("Faisons connaissance", "Ton prénom sert seulement à te saluer sur l'accueil.")
            TextField("Ton prénom (facultatif)", text: $userName)
                .textContentType(.givenName)
                .padding()
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                Text("Ta monnaie").font(.riseCardTitle)
                Picker("Monnaie", selection: $currencyCode) {
                    ForEach(Currency.all) { Text($0.name).tag($0.code) }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, RiseSpacing.xs)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                Text("Les montants ne sont pas convertis : choisis la monnaie que tu utilises au quotidien.")
                    .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }

    private var budget: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.l) {
            title("Ton budget de départ", "Tu pourras tout ajuster ensuite, catégorie par catégorie.")
            choiceCard(.example, icon: "list.bullet.rectangle.portrait", title: "Partir d'un exemple",
                       detail: "Budgets types (alimentation, transport, loyer en provision…) à adapter. Montants pensés en FCFA.")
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

    private var protection: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.l) {
            title("Protection et rappels", "Deux réglages facultatifs, modifiables à tout moment.")
            RiseCard {
                Toggle(isOn: Binding(
                    get: { lockEnabled },
                    set: { newValue in
                        if newValue {
                            Task { if await AppLockService.confirmOwner() { lockEnabled = true } }
                        } else {
                            lockEnabled = false
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Verrouiller avec \(AppLockService.biometryName)").font(.headline)
                        Text("Personne d'autre ne voit tes finances.").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                .disabled(!AppLockService.canAuthenticate)
            }
            RiseCard {
                Toggle(isOn: $wantsNotifications) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rappels et encouragements").font(.headline)
                        Text("Rappel du soir pour noter tes dépenses, bilan du dimanche, dépassements de budget. iOS te demandera l'autorisation.")
                            .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
            }
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(RiseColor.critical)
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
            Button(step == .welcome ? "Commencer" : (step == .protection ? "Terminer" : "Continuer")) {
                if step == .protection {
                    Task { await finish() }
                } else {
                    step = Step(rawValue: step.rawValue + 1) ?? .protection
                }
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
            try modelContext.save()
        } catch {
            errorMessage = "Le budget de départ n'a pas pu être créé. Tu pourras le définir dans Paramètres."
        }
        UserDefaults.standard.set(wantsNotifications, forKey: SettingsKey.dailyReminderEnabled)
        UserDefaults.standard.set(wantsNotifications, forKey: SettingsKey.weeklyReviewEnabled)
        UserDefaults.standard.set(wantsNotifications, forKey: SettingsKey.budgetAlertsEnabled)
        if wantsNotifications {
            _ = await NotificationService.requestAuthorization()
            await NotificationService.reschedule()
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
