import PhotosUI
import SwiftData
import SwiftUI

/// Message de la conversation avec RISE.
struct AssistantMessage: Identifiable, Equatable {
    enum Role { case rise, user }
    let id = UUID()
    var role: Role
    var text: String
}

/// Premier lancement : RISE se présente et pose ses questions une à une, en commençant par le rêve.
/// En mode `dreamOnly`, la même conversation sert aux personnes déjà inscrites pour ajouter leur rêve.
struct AssistantOnboardingView: View {
    enum Mode { case full, dreamOnly }
    enum Step: Equatable { case name, dream, cost, photo, job, income, payday, habits, habitSetup, expenses, tone, plan }

    var mode: Mode
    var onFinish: () -> Void

    init(mode: Mode = .full, onFinish: @escaping () -> Void = {}) {
        self.mode = mode
        self.onFinish = onFinish
        _step = State(initialValue: mode == .full ? .name : .dream)
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.currencyCode) private var currencyCode = Currency.default.code
    @AppStorage(SettingsKey.plannedMonthlyIncome) private var plannedIncome = 0
    @AppStorage(SettingsKey.assistantTone) private var toneRaw = AssistantTone.gentle.rawValue
    @AppStorage(SettingsKey.onboardingCompleted) private var onboardingCompleted = false
    @AppStorage(SettingsKey.occupation) private var occupationRaw = ""
    @AppStorage(SettingsKey.payday) private var storedPayday = 0

    @State private var messages: [AssistantMessage] = []
    @State private var step: Step
    @State private var dream = ""
    @State private var dreamDraft = ""
    @State private var costText = ""
    @State private var horizon: DreamHorizon?
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var incomeText = ""
    @State private var occupation: Occupation?
    @State private var paydayChoice = 25
    @State private var monthlyPlan = MonthlyPlan()
    @State private var nameDraft = ""
    @State private var isFinishing = false
    @State private var isChoosingProfile = false
    @State private var hasSavedProfiles = false

    private var currency: Currency { Currency.with(code: currencyCode) }
    private var tone: AssistantTone { AssistantTone(rawValue: toneRaw) ?? .gentle }
    private var cost: Int64 { MoneyFormatter.parse(costText, currency: currency) ?? 0 }
    private var income: Int64 { MoneyFormatter.parse(incomeText, currency: currency) ?? 0 }

    var body: some View {
        if step == .habitSetup {
            AddictionSetupView(isOnboarding: true) {
                say(user: "C'est noté.")
                ask(AssistantVoice.expensesQuestion, next: .expenses)
            }
            .transition(.opacity)
        } else if step == .expenses {
            PlannedExpensesView(income: income, currency: currency) { plan in
                answerExpenses(plan)
            }
            .transition(.opacity)
        } else {
            conversation
        }
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: RiseSpacing.s) {
                        ForEach(messages) { message in
                            AssistantBubble(message: message).id(message.id)
                        }
                        if step == .plan { planCard }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(RiseSpacing.m)
                }
                .scrollDismissesKeyboard(.interactively)
                // Retour du questionnaire ou des dépenses : on reprend en bas de la conversation.
                .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: messages.count) { _, _ in
                    withAnimation(.snappy) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onChange(of: step) { _, _ in
                    withAnimation(.snappy) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
            inputPanel
                .padding(RiseSpacing.m)
                .background(RiseColor.surface.ignoresSafeArea(edges: .bottom))
        }
        .background(RiseColor.background.ignoresSafeArea())
        .onAppear(perform: start)
    }

    private var header: some View {
        HStack(spacing: RiseSpacing.s) {
            AssistantAvatar(size: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text("RISE").font(.headline).foregroundStyle(RiseColor.ink)
                Text("Ton partenaire financier").font(.caption).foregroundStyle(RiseColor.inkSecondary)
            }
            Spacer()
            if mode == .dreamOnly {
                Button("Fermer") { dismiss() }
            } else if step == .name && hasSavedProfiles {
                // Après une déconnexion : reprendre un profil enregistré sur cet iPhone.
                Button("Reprendre un profil") { isChoosingProfile = true }
                    .font(.subheadline)
            }
        }
        .onAppear { hasSavedProfiles = mode == .full && !ProfileStore.list().isEmpty }
        .sheet(isPresented: $isChoosingProfile) {
            NavigationStack { ProfilesView() }
        }
        .padding(.horizontal, RiseSpacing.m)
        .padding(.vertical, RiseSpacing.s)
    }

    // MARK: Réponses possibles à chaque question

    @ViewBuilder
    private var inputPanel: some View {
        switch step {
        case .dream:
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                FlowLayout(spacing: RiseSpacing.xs) {
                    ForEach(DreamOption.all) { option in
                        chip(option.name, systemImage: option.symbol) { answerDream(option.name) }
                    }
                }
                textInput("Ou écris ton rêve…", text: $dreamDraft, label: "Mon rêve") {
                    answerDream(dreamDraft)
                }
            }
        case .cost:
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                amountInput("Coût du rêve", text: $costText)
                FlowLayout(spacing: RiseSpacing.xs) {
                    ForEach(DreamHorizon.allCases) { option in
                        chip(option.label, isSelected: horizon == option) { horizon = option }
                    }
                }
                Button("Continuer", action: answerCost)
                    .buttonStyle(.risePrimary)
                    .disabled(cost <= 0 || horizon == nil)
            }
        case .photo:
            VStack(spacing: RiseSpacing.s) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choisir une photo", systemImage: "photo")
                }
                .buttonStyle(.risePrimary)
                .onChange(of: photoItem) { _, item in
                    Task { await loadPhoto(item) }
                }
                Button("Plus tard") { answerPhoto(skipped: true) }
                    .buttonStyle(.riseSecondary)
            }
        case .income:
            VStack(spacing: RiseSpacing.s) {
                amountInput("Revenu mensuel", text: $incomeText)
                Button("Continuer", action: answerIncome)
                    .buttonStyle(.risePrimary)
                    .disabled(income <= 0)
                Button("Je préfère ne pas le dire") {
                    incomeText = ""
                    answerIncome()
                }
                .font(.subheadline)
            }
        case .job:
            VStack(spacing: RiseSpacing.xs) {
                ForEach(Occupation.allCases) { option in
                    Button { answerJob(option) } label: {
                        Label(option.label, systemImage: option.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(RiseSpacing.s)
                            .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                }
            }
        case .payday:
            VStack(spacing: RiseSpacing.s) {
                HStack {
                    Text("Ma paie tombe").foregroundStyle(RiseColor.ink)
                    Spacer()
                    Picker("Jour de paie", selection: $paydayChoice) {
                        ForEach(Payday.choices, id: \.self) { Text(Payday.label($0)).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("Jour de paie")
                }
                .padding(.horizontal, RiseSpacing.s)
                .padding(.vertical, RiseSpacing.xs)
                .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                Button("Continuer") { answerPayday(paydayChoice) }
                    .buttonStyle(.risePrimary)
                Button("Pas de jour fixe") { answerPayday(0) }
                    .font(.subheadline)
            }
        case .expenses:
            EmptyView()
        case .habits:
            VStack(spacing: RiseSpacing.s) {
                Button("Oui, j'en ai une") { answerHabits(true) }
                    .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                Button("Non, aucune") { answerHabits(false) }
                    .buttonStyle(.riseSecondary)
            }
        case .habitSetup:
            EmptyView()
        case .name:
            VStack(spacing: RiseSpacing.s) {
                textInput("Ton prénom", text: $nameDraft, label: "Ton prénom") { answerName(nameDraft) }
                Button("Passer") { answerName("") }
                    .font(.subheadline)
            }
        case .tone:
            VStack(spacing: RiseSpacing.s) {
                ForEach(AssistantTone.allCases) { option in
                    Button { answerTone(option) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.label).font(.headline)
                            Text(option.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(RiseSpacing.s + 2)
                        .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                }
            }
        case .plan:
            Button(isFinishing ? "Un instant…" : "C'est parti") { Task { await finish() } }
                .buttonStyle(.risePrimary)
                .disabled(isFinishing)
        }
    }

    private var planCard: some View {
        LifeGoalCard(
            item: LifeGoalItem(id: UUID(), name: dream, systemImage: DreamOption.symbol(for: dream), saved: 0, target: cost,
                               targetDate: horizon?.targetDate(), photoData: photoData),
            line: nil
        )
        .padding(.top, RiseSpacing.xs)
    }

    // MARK: Déroulé

    private func start() {
        guard messages.isEmpty else { return }
        if mode == .full {
            say(AssistantVoice.intro)
            ask(AssistantVoice.nameQuestion, next: .name)
        } else {
            ask(AssistantVoice.dreamQuestion, next: .dream)
        }
    }

    private func answerDream(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        dream = trimmed
        say(user: trimmed)
        let reaction = AssistantMessage(role: .rise, text: AssistantVoice.dreamReaction(trimmed, tone: tone))
        messages.append(reaction)
        personalize(reaction.id, prompt: "Mon plus grand rêve dans la vie : \(trimmed). Réagis pour m'encourager.")
        ask(AssistantVoice.costQuestion, next: .cost)
    }

    private func answerCost() {
        guard cost > 0, let horizon else { return }
        say(user: "\(MoneyFormatter.string(cost, currency: currency)), d'ici \(horizon.label)")
        ask(AssistantVoice.photoQuestion, next: .photo)
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        photoData = PhotoResizer.jpeg(from: data) ?? data
        answerPhoto(skipped: false)
    }

    private func answerPhoto(skipped: Bool) {
        guard step == .photo else { return }
        say(user: skipped ? "Plus tard" : "Voilà mon rêve 📸")
        if mode == .dreamOnly {
            ask(AssistantVoice.toneQuestion, next: .tone)
        } else {
            ask(AssistantVoice.jobQuestion, next: .job)
        }
    }

    private func answerJob(_ option: Occupation) {
        occupation = option
        say(user: option.label)
        ask(AssistantVoice.incomeQuestion, next: .income)
    }

    private func answerIncome() {
        say(user: income > 0 ? "\(MoneyFormatter.string(income, currency: currency)) par mois" : "Je préfère ne pas le dire")
        if occupation?.hasPayday == true {
            ask(AssistantVoice.paydayQuestion, next: .payday)
        } else {
            ask(AssistantVoice.habitQuestion, next: .habits)
        }
    }

    private func answerPayday(_ day: Int) {
        storedPayday = day
        say(user: Payday.label(day))
        ask(AssistantVoice.habitQuestion, next: .habits)
    }

    private func answerHabits(_ hasHabit: Bool) {
        say(user: hasHabit ? "Oui, j'en ai une" : "Non, aucune")
        if hasHabit {
            withAnimation { step = .habitSetup }
        } else {
            ask(AssistantVoice.expensesQuestion, next: .expenses)
        }
    }

    private func answerExpenses(_ plan: MonthlyPlan) {
        monthlyPlan = plan
        say(user: plan.isEmpty ? "Je le ferai plus tard" : "Voilà mes dépenses du mois")
        say(AssistantVoice.expensesSummary(plan, income: income, tone: tone, currency: currency))
        ask(AssistantVoice.toneQuestion, next: .tone)
    }

    private func answerName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        userName = trimmed
        say(user: trimmed.isEmpty ? "Je passe" : trimmed)
        ask(AssistantVoice.nameReaction(trimmed, tone: tone), next: .dream)
    }

    private func answerTone(_ option: AssistantTone) {
        toneRaw = option.rawValue
        say(user: option.label)
        if mode == .full { say(AssistantVoice.greeting(name: userName, tone: option)) }
        if let horizon {
            say(AssistantVoice.plan(dream: dream, cost: cost, horizon: horizon, income: mode == .full ? income : Int64(plannedIncome), tone: option, currency: currency))
        }
        withAnimation(.snappy) { step = .plan }
    }

    private func finish() async {
        guard !isFinishing else { return }
        isFinishing = true
        do {
            if mode == .full {
                try SeedDataService.seedCategoriesIfNeeded(in: modelContext)
                if !monthlyPlan.isEmpty {
                    try SeedDataService.applyMonthlyPlan(monthlyPlan, in: modelContext)
                }
                plannedIncome = Int(income)
                occupationRaw = occupation?.rawValue ?? ""
                try SeedDataService.addDefaultAlertRuleIfNeeded(in: modelContext, currency: currency)
            }
            try LifeGoalActions.setLifeGoal(name: dream, cost: cost, targetDate: horizon?.targetDate(), photoData: photoData, in: modelContext)
            try modelContext.save()
        } catch {
            print("RISE : plan de départ incomplet (\(error))")
        }
        Haptics.success()
        onFinish()
        if mode == .full {
            onboardingCompleted = true
        } else {
            dismiss()
        }
    }

    // MARK: Éléments

    private func say(_ text: String) {
        messages.append(AssistantMessage(role: .rise, text: text))
    }

    private func say(user text: String) {
        messages.append(AssistantMessage(role: .user, text: text))
    }

    private func ask(_ question: String, next: Step) {
        say(question)
        withAnimation(.snappy) { step = next }
    }

    /// Remplace la phrase prévue par une réponse du modèle d'Apple, s'il est disponible sur l'iPhone.
    private func personalize(_ id: UUID, prompt: String) {
        let tone = tone
        Task {
            guard let reply = await AssistantModel.shortReply(to: prompt, tone: tone),
                  let index = messages.firstIndex(where: { $0.id == id }) else { return }
            withAnimation { messages[index].text = reply }
        }
    }

    private func chip(_ title: String, systemImage: String? = nil, isSelected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, RiseSpacing.s)
            .padding(.vertical, RiseSpacing.xs)
            .foregroundStyle(isSelected ? RiseColor.onTint : RiseColor.ink)
            .background(isSelected ? RiseColor.accent : RiseColor.background, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func textInput(_ prompt: String, text: Binding<String>, label: String, onSubmit: @escaping () -> Void) -> some View {
        HStack(spacing: RiseSpacing.xs) {
            TextField(prompt, text: text)
                .submitLabel(.send)
                .onSubmit(onSubmit)
                .padding(.horizontal, RiseSpacing.s)
                .padding(.vertical, RiseSpacing.xs + 2)
                .background(RiseColor.background, in: Capsule())
                .accessibilityLabel(label)
            Button(action: onSubmit) {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .tint(RiseColor.accent)
            .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Envoyer")
        }
    }

    private func amountInput(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: RiseSpacing.xs) {
            TextField("0", text: text)
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .accessibilityLabel(label)
                .onChange(of: text.wrappedValue) { _, value in
                    let formatted = MoneyFormatter.formatInput(value, currency: currency)
                    if formatted != value { text.wrappedValue = formatted }
                }
            if mode == .full {
                Menu {
                    Picker("Monnaie", selection: $currencyCode) {
                        ForEach(Currency.all) { Text($0.name).tag($0.code) }
                    }
                } label: {
                    Label(currency.symbol, systemImage: "chevron.up.chevron.down")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityLabel("Monnaie : \(currency.name)")
            } else {
                Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .padding(.horizontal, RiseSpacing.s)
        .padding(.vertical, RiseSpacing.xs + 2)
        .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
    }
}

/// Bulle de conversation : RISE à gauche, la personne à droite.
struct AssistantBubble: View {
    let message: AssistantMessage

    var body: some View {
        HStack(alignment: .bottom, spacing: RiseSpacing.xs) {
            if message.role == .rise {
                AssistantAvatar(size: 26)
            } else {
                Spacer(minLength: 48)
            }
            Text(message.text)
                .font(.body)
                .foregroundStyle(message.role == .rise ? RiseColor.ink : RiseColor.onTint)
                .padding(.horizontal, RiseSpacing.s + 2)
                .padding(.vertical, RiseSpacing.xs + 2)
                .background(message.role == .rise ? RiseColor.surface : RiseColor.accent,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .fixedSize(horizontal: false, vertical: true)
            if message.role == .rise { Spacer(minLength: 48) }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Avatar de RISE.
struct AssistantAvatar: View {
    var size: CGFloat = 32

    var body: some View {
        Text("R")
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(RiseColor.onTint)
            .frame(width: size, height: size)
            .background(RiseColor.accent, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Liste des dépenses prévues chaque mois, remplie une seule fois à l'inscription.
/// Le loyer peut être payé en une fois pour l'année : RISE le met alors en réserve chaque mois.
struct PlannedExpensesView: View {
    let income: Int64
    let currency: Currency
    var onDone: (MonthlyPlan) -> Void

    private struct Row: Identifiable {
        var id = UUID()
        var name: String
        var symbol: String
        var text = ""
        var isCustom = false
    }

    @State private var rentText = ""
    @State private var rentPaidYearly = false
    @State private var rows: [Row] = PlannedExpense.suggestions.map { Row(name: $0.name, symbol: $0.symbol) }

    private var plan: MonthlyPlan {
        MonthlyPlan(
            rent: MoneyFormatter.parse(rentText, currency: currency) ?? 0,
            rentPaidYearly: rentPaidYearly,
            expenses: rows.map { row in
                PlannedExpense(id: row.id, name: row.name.trimmingCharacters(in: .whitespacesAndNewlines), symbol: row.symbol,
                               amount: MoneyFormatter.parse(row.text, currency: currency) ?? 0, isCustom: row.isCustom)
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: RiseSpacing.m) {
                    AssistantBubble(message: AssistantMessage(role: .rise, text: AssistantVoice.expensesQuestion))
                    if !plan.isEmpty { chartCard }
                    rentCard
                    RiseCard {
                        VStack(spacing: RiseSpacing.s) {
                            ForEach($rows) { $row in
                                expenseRow($row)
                                if row.id != rows.last?.id { Divider() }
                            }
                        }
                    }
                    Button {
                        rows.append(Row(name: "", symbol: "tag", isCustom: true))
                    } label: {
                        Label("Ajouter une autre dépense", systemImage: "plus.circle")
                    }
                    .font(.subheadline.weight(.semibold))
                    .tint(RiseColor.accent)
                }
                .padding(RiseSpacing.m)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(RiseColor.background.ignoresSafeArea())
    }

    /// Diagramme : la part de chaque dépense prévue, et ce qui reste du revenu.
    private var chartCard: some View {
        let slices = plan.slices(income: income)
        return ChartCard(title: "Mon mois en un coup d'œil", subtitle: income > 0 ? "Sur ton revenu de \(MoneyFormatter.string(income, currency: currency))" : nil) {
            CategoryBreakdownChart(shares: slices.map { slice in
                CategoryShare(id: Self.stableID(slice.name), name: slice.name, color: slice.color, amount: slice.amount)
            })
            .environment(\.riseCurrency, currency)
            .animation(.snappy, value: slices)
        }
    }

    /// Identifiant stable par nom, pour que le diagramme s'anime au lieu de se redessiner.
    private static func stableID(_ name: String) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        for (index, byte) in name.utf8.enumerated() { bytes[index % 16] &+= byte &+ UInt8(truncatingIfNeeded: index) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private var rentCard: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(spacing: RiseSpacing.s) {
                    CategoryIcon(systemImage: "house")
                    Text("Loyer par mois").font(.subheadline.weight(.semibold)).foregroundStyle(RiseColor.ink)
                    Spacer()
                    amountField(text: $rentText, label: "Loyer par mois")
                }
                Toggle(isOn: $rentPaidYearly) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Je paie l'année en une fois").font(.subheadline)
                        Text("RISE mettra le loyer en réserve chaque mois pour la prochaine échéance.")
                            .font(.caption).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                .tint(RiseColor.gold)
            }
        }
    }

    private func expenseRow(_ row: Binding<Row>) -> some View {
        HStack(spacing: RiseSpacing.s) {
            CategoryIcon(systemImage: row.wrappedValue.symbol)
            if row.wrappedValue.isCustom {
                TextField("Nom de la dépense", text: row.name)
                    .font(.subheadline)
                    .accessibilityLabel("Nom de la dépense")
            } else {
                Text(row.wrappedValue.name).font(.subheadline).foregroundStyle(RiseColor.ink)
            }
            Spacer(minLength: RiseSpacing.xs)
            amountField(text: row.text, label: row.wrappedValue.isCustom ? "Montant de la dépense ajoutée" : "Montant : \(row.wrappedValue.name)")
        }
    }

    private func amountField(text: Binding<String>, label: String) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 110)
                .accessibilityLabel(label)
                .onChange(of: text.wrappedValue) { _, value in
                    let formatted = MoneyFormatter.formatInput(value, currency: currency)
                    if formatted != value { text.wrappedValue = formatted }
                }
            Text(currency.symbol).font(.caption).foregroundStyle(RiseColor.inkSecondary)
        }
        .padding(.horizontal, RiseSpacing.xs)
        .padding(.vertical, 6)
        .background(RiseColor.background, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
    }

    private var footer: some View {
        let plan = self.plan
        return VStack(spacing: RiseSpacing.s) {
            HStack {
                Text("Total prévu par mois").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                Spacer()
                Text(MoneyFormatter.string(plan.monthlyTotal, currency: currency)).font(.headline).monospacedDigit()
            }
            if let remaining = plan.remaining(income: income) {
                HStack {
                    Text(remaining >= 0 ? "Il te reste" : "Dépasse ton revenu de").font(.subheadline).foregroundStyle(RiseColor.inkSecondary)
                    Spacer()
                    Text(MoneyFormatter.string(abs(remaining), currency: currency))
                        .font(.headline).monospacedDigit()
                        .foregroundStyle(remaining >= 0 ? RiseColor.accent : RiseColor.warning)
                }
                .accessibilityElement(children: .combine)
            }
            Button("Continuer") { onDone(plan) }
                .buttonStyle(.risePrimary)
                .disabled(plan.isEmpty)
            Button("Je le ferai plus tard") { onDone(MonthlyPlan()) }
                .font(.subheadline)
        }
        .padding(RiseSpacing.m)
        .background(RiseColor.surface.ignoresSafeArea(edges: .bottom))
    }
}
