import SwiftData
import SwiftUI

/// Ajout ou modification d'une dépense ou d'un revenu.
/// Avant l'enregistrement, les seuils d'alerte sont vérifiés et peuvent proposer un moment de réflexion.
struct EntryEditorView: View {
    /// Opération à modifier, ou `nil` pour une nouvelle opération.
    let entry: LedgerEntry?
    var initialKind: EntryKind = .expense
    var initialCategory: BudgetCategory? = nil
    var initialAmount: Int64? = nil
    var initialTitle: String = ""
    /// Appelé après un enregistrement réussi (ex. une envie de dépenser devenue dépense).
    var onSaved: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @Query(filter: #Predicate<BudgetCategory> { !$0.isArchived }, sort: \BudgetCategory.sortOrder)
    private var categories: [BudgetCategory]
    @Query private var alertRules: [AlertRule]
    @Query private var plans: [RecoveryPlan]
    @Query private var urges: [UrgeLog]
    @Query(filter: #Predicate<LedgerEntry> { $0.kindRaw == "expense" }) private var expenseEntries: [LedgerEntry]

    @State private var kind: EntryKind = .expense
    @State private var amountText = ""
    @State private var title = ""
    @State private var note = ""
    @State private var date = Date.now
    @State private var category: BudgetCategory?
    @State private var pendingAlert: AlertRuleValue?
    @State private var isConfirmingDelete = false
    @State private var didLoad = false
    @State private var errorMessage: String?
    @State private var showsDetails = false

    private var isEditing: Bool { entry != nil }
    /// Saisie rapide : montant, puis un toucher sur la catégorie enregistre l'opération.
    private var isQuickEntry: Bool { entry == nil && !showsDetails }
    /// Seuls les dépenses et revenus se modifient ici ; l'épargne et les provisions ont leurs propres écrans.
    private var isKindEditable: Bool { entry == nil || entry?.kind == .expense || entry?.kind == .income }

    private var categoryKind: CategoryKind { kind == .income ? .income : .expense }
    /// Catégories proposées, les plus utilisées en premier.
    private var visibleCategories: [BudgetCategory] {
        CategoryOrdering.byUsage(
            categories.filter { $0.kind == categoryKind && $0.role != .savings },
            count: { $0.entries?.count ?? 0 },
            sortOrder: \.sortOrder
        )
    }

    private var amount: Int64? { MoneyFormatter.parse(amountText, currency: currency) }
    private var canSave: Bool {
        guard let amount, amount > 0 else { return false }
        return !isKindEditable || category != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if isKindEditable && !isEditing {
                    Section {
                        Picker("Type", selection: $kind) {
                            Text("Dépense").tag(EntryKind.expense)
                            Text("Revenu").tag(EntryKind.income)
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }

                Section {
                    AmountField(text: $amountText, autoFocus: entry == nil)
                        .padding(.vertical, RiseSpacing.s)
                }

                if isKindEditable {
                    Section {
                        CategoryGrid(categories: visibleCategories, selection: $category, onPick: pickCategory)
                            .listRowInsets(EdgeInsets(top: RiseSpacing.s, leading: RiseSpacing.s, bottom: RiseSpacing.s, trailing: RiseSpacing.s))
                    } header: {
                        Text("Catégorie")
                    } footer: {
                        if isQuickEntry {
                            Text("Saisis le montant puis touche une catégorie : c'est enregistré.")
                        }
                    }
                } else if let entry {
                    Section {
                        LabeledContent("Type", value: entry.kind.label)
                        if let name = entry.goal?.name ?? entry.provision?.name {
                            LabeledContent("Pour", value: name)
                        }
                    }
                }

                if let impact = betImpact {
                    Section {
                        BetImpactNotice(impact: impact, addiction: impactAddiction)
                    } header: {
                        Text("Recovery")
                    }
                }

                if showsDetails || isEditing {
                    Section {
                        TextField(kind == .income ? "Libellé (ex. salaire de décembre)" : "Libellé (ex. marché, plein d'essence)", text: $title)
                        DatePicker("Date", selection: $date, in: ...Date.now.addingTimeInterval(86_400 * 366))
                        TextField("Note (facultatif)", text: $note, axis: .vertical)
                            .lineLimit(1...4)
                    }
                } else {
                    Section {
                        Button {
                            withAnimation { showsDetails = true }
                        } label: {
                            Label("Plus de détails (libellé, date, note)", systemImage: "plus.circle")
                        }
                    }
                }

                if isEditing {
                    Section {
                        Button("Supprimer l'opération", role: .destructive) { isConfirmingDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: attemptSave)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: load)
            .onChange(of: kind) { _, _ in
                if category?.kind != categoryKind { category = nil }
            }
            .sheet(item: Binding(get: { pendingAlert.map(IdentifiedAlert.init) }, set: { pendingAlert = $0?.rule })) { item in
                ReflectionSheet(
                    amount: amount ?? 0,
                    categoryName: category?.name ?? "",
                    rule: item.rule,
                    onContinue: {
                        logDecision(.continued, rule: item.rule)
                        pendingAlert = nil
                        save()
                    },
                    onCancel: {
                        logDecision(.cancelled, rule: item.rule)
                        pendingAlert = nil
                    }
                )
                .presentationDetents([.large])
            }
            .confirmationDialog("Supprimer cette opération ?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive, action: deleteEntry)
            } message: {
                Text("Elle disparaîtra de l'historique et des calculs.")
            }
            .alert("Enregistrement impossible", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    /// Toucher une catégorie : en saisie rapide, avec un montant, l'opération est enregistrée aussitôt.
    /// Pour une catégorie d'addiction, l'effet sur le parcours s'affiche d'abord et l'enregistrement reste manuel.
    private func pickCategory(_ picked: BudgetCategory) {
        category = picked
        guard isQuickEntry, let amount, amount > 0, !picked.role.isAddiction else { return }
        attemptSave()
    }

    private var impactAddiction: AddictionKind {
        guard let category else { return .sportsBetting }
        return plans.first { $0.category?.uuid == category.uuid }?.addiction ?? .sportsBetting
    }

    /// Effet de ce pari sur le parcours Recovery (nouvelle mise de la catégorie Paris uniquement).
    private var betImpact: BetImpact? {
        guard entry == nil, kind == .expense, let category, category.role.isAddiction else { return nil }
        let builder = SnapshotBuilder()
        let plan = plans.first { $0.category?.uuid == category.uuid } ?? (category.role == .betting ? plans.first { $0.addiction == .sportsBetting } : nil)
        guard let plan else { return nil }
        let bets = builder.bets(from: expenseEntries, plan: plan)
        let start = builder.recoveryStart(plan: plan, bets: bets, urges: builder.urges(urges, for: plan).map(\.value))
        return RecoveryStatsService().betImpact(
            amount: amount ?? 0, date: date, bets: bets, start: start,
            weeklyLimit: plan.mode == .reduce ? plan.weeklyLimit : nil
        )
    }

    private var navigationTitle: String {
        if let entry { return "Modifier · \(entry.kind.label.lowercased())" }
        return kind == .income ? "Nouveau revenu" : "Nouvelle dépense"
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        if let entry {
            kind = entry.kind
            amountText = MoneyFormatter.inputString(entry.amount, currency: currency)
            title = entry.title
            note = entry.note
            date = entry.date
            category = entry.category
        } else {
            kind = initialKind
            category = initialCategory
            title = initialTitle
            if let initialAmount, initialAmount > 0 {
                amountText = MoneyFormatter.inputString(initialAmount, currency: currency)
            }
        }
    }

    private func attemptSave() {
        guard let amount, amount > 0 else { return }
        let previous = (entry?.kind == kind) ? entry?.amount : nil
        let categoryChanged = entry != nil && entry?.category?.uuid != category?.uuid
        if let rule = AlertEvaluator.triggeredRule(
            amount: amount,
            kind: kind,
            categoryID: category?.uuid,
            previousAmount: categoryChanged ? nil : previous,
            rules: alertRules.map(\.value)
        ) {
            pendingAlert = rule
        } else {
            save()
        }
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let entry {
            entry.amount = amount
            entry.title = trimmedTitle
            entry.note = trimmedNote
            entry.date = date
            if isKindEditable { entry.category = category }
            entry.updatedAt = .now
        } else {
            let newEntry = LedgerEntry(amount: amount, kind: kind, date: date, title: trimmedTitle, note: trimmedNote, category: category)
            modelContext.insert(newEntry)
        }
        do {
            try modelContext.save()
            Haptics.success()
            notifyIfOverBudget()
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Notification locale si cette dépense fait dépasser le budget de sa catégorie (une fois par mois et par catégorie).
    private func notifyIfOverBudget() {
        guard kind == .expense, let category else { return }
        let entries = ((try? modelContext.fetch(FetchDescriptor<LedgerEntry>())) ?? []).map(\.value)
        let lines = ((try? modelContext.fetch(FetchDescriptor<BudgetLine>())) ?? []).compactMap(\.value)
        let calculator = BudgetCalculator()
        let over = calculator.overBudget(categoryID: category.uuid, date: date, entries: entries, lines: lines)
        guard over > 0 else { return }
        NotificationService.notifyBudgetExceeded(
            categoryName: category.name,
            categoryID: category.uuid,
            monthKey: calculator.calendar.monthKey(for: date),
            overBy: MoneyFormatter.string(over, currency: currency)
        )
    }

    private func logDecision(_ decision: AlertDecisionKind, rule: AlertRuleValue) {
        modelContext.insert(AlertDecision(amount: amount ?? 0, categoryName: category?.name ?? "", thresholdAmount: rule.amount, decision: decision))
        try? modelContext.save()
    }

    private func deleteEntry() {
        guard let entry else { return }
        modelContext.delete(entry)
        try? modelContext.save()
        dismiss()
    }
}

/// Message bienveillant sur l'effet d'un pari : série remise à zéro, limite de la semaine.
struct BetImpactNotice: View {
    let impact: BetImpact
    var addiction: AddictionKind = .sportsBetting
    @Environment(\.riseCurrency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            if impact.resetsStreak {
                Label("Cette dépense remet ton compteur de \(impact.streakBefore) jour\(impact.streakBefore > 1 ? "s" : "") « \(addiction.withoutLabel.lowercased()) » à zéro. Ta plus longue série et tes envies surmontées restent acquises.", systemImage: "arrow.counterclockwise")
            }
            if let limit = impact.weeklyLimit {
                Label("Cette semaine : \(MoneyFormatter.string(impact.weekSpentAfter, currency: currency)) sur ta limite de \(MoneyFormatter.string(limit, currency: currency)).", systemImage: "gauge.with.dots.needle.50percent")
                    .foregroundStyle(impact.exceedsLimit ? RiseColor.critical : RiseColor.ink)
            }
            Text("Noter honnêtement chaque écart fait partie du chemin.")
                .foregroundStyle(RiseColor.inkSecondary)
        }
        .font(.footnote)
        .foregroundStyle(RiseColor.ink)
        .tint(RiseColor.recovery)
    }
}

/// Enveloppe identifiable pour présenter une alerte en feuille.
private struct IdentifiedAlert: Identifiable {
    let rule: AlertRuleValue
    var id: UUID { rule.id }
}

/// Grille de sélection de catégorie.
struct CategoryGrid: View {
    let categories: [BudgetCategory]
    @Binding var selection: BudgetCategory?
    /// Appelé après chaque choix (la saisie rapide s'en sert pour enregistrer).
    var onPick: (BudgetCategory) -> Void = { _ in }

    private let columns = [GridItem(.adaptive(minimum: 78), spacing: RiseSpacing.xs)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: RiseSpacing.s) {
            ForEach(categories) { category in
                let isSelected = selection?.uuid == category.uuid
                Button {
                    selection = category
                    Haptics.selection()
                    onPick(category)
                } label: {
                    VStack(spacing: 6) {
                        CategoryIcon(systemImage: category.symbolName, tint: category.color.color, size: 40)
                            .overlay(
                                Circle().strokeBorder(category.color.color, lineWidth: isSelected ? 2 : 0)
                            )
                        Text(category.name)
                            .font(.caption2.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? RiseColor.ink : RiseColor.inkSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .frame(height: 28, alignment: .top)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(isSelected ? category.color.color.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: RiseRadius.chip, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(category.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// Ordre des catégories proposées à la saisie.
enum CategoryOrdering {
    /// Les plus utilisées d'abord ; à égalité, l'ordre défini dans les réglages.
    static func byUsage<T>(_ items: [T], count: (T) -> Int, sortOrder: (T) -> Int) -> [T] {
        items.enumerated()
            .map { (offset: $0.offset, item: $0.element, uses: count($0.element), order: sortOrder($0.element)) }
            .sorted { lhs, rhs in
                if lhs.uses != rhs.uses { return lhs.uses > rhs.uses }
                if lhs.order != rhs.order { return lhs.order < rhs.order }
                return lhs.offset < rhs.offset
            }
            .map(\.item)
    }
}
