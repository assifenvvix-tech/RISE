import SwiftData
import SwiftUI

/// Liste des seuils d'alerte personnalisés.
struct AlertRulesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.riseCurrency) private var currency
    @Query(sort: \AlertRule.amount) private var rules: [AlertRule]
    @Query private var decisions: [AlertDecision]

    @State private var editing: AlertRule?
    @State private var isCreating = false

    var body: some View {
        List {
            Section {
                Text("Quand une dépense atteint ou dépasse un seuil, RISE te propose un court moment de réflexion avant de l'enregistrer. RISE ne bloque jamais un paiement : la décision reste la tienne.")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .listRowBackground(Color.clear)
            }
            Section("Mes seuils") {
                if rules.isEmpty {
                    Text("Aucun seuil. Ajoute-en un avec le bouton +.")
                        .foregroundStyle(RiseColor.inkSecondary)
                }
                ForEach(rules) { rule in
                    Button { editing = rule } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("À partir de \(MoneyFormatter.string(rule.amount, currency: currency))")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(rule.isEnabled ? RiseColor.ink : RiseColor.inkSecondary)
                                Text(scopeText(rule) + " · \(rule.reflectionSeconds) s de réflexion")
                                    .font(.footnote)
                                    .foregroundStyle(RiseColor.inkSecondary)
                            }
                            Spacer()
                            if !rule.isEnabled { Text("Désactivé").font(.caption).foregroundStyle(RiseColor.inkSecondary) }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(rules[index]) }
                    try? modelContext.save()
                }
            }
            if !decisions.isEmpty {
                Section("Bilan des moments de réflexion") {
                    let cancelled = decisions.filter { $0.decision == .cancelled }
                    LabeledContent("Alertes déclenchées", value: "\(decisions.count)")
                    LabeledContent("Dépenses non enregistrées", value: "\(cancelled.count)")
                    LabeledContent("Montant non dépensé", value: MoneyFormatter.string(cancelled.reduce(0) { $0 + $1.amount }, currency: currency))
                }
            }
        }
        .navigationTitle("Seuils d'alerte")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { isCreating = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Nouveau seuil")
        }
        .sheet(item: $editing) { AlertRuleEditorView(rule: $0) }
        .sheet(isPresented: $isCreating) { AlertRuleEditorView(rule: nil) }
    }

    private func scopeText(_ rule: AlertRule) -> String {
        if rule.appliesToAllCategories { return "Toutes les dépenses" }
        let names = (rule.categories ?? []).map(\.name)
        return names.isEmpty ? "Aucune catégorie" : names.joined(separator: ", ")
    }
}

/// Création ou modification d'un seuil d'alerte.
struct AlertRuleEditorView: View {
    let rule: AlertRule?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query(filter: #Predicate<BudgetCategory> { !$0.isArchived && $0.kindRaw == "expense" }, sort: \BudgetCategory.sortOrder)
    private var categories: [BudgetCategory]

    @State private var amountText = ""
    @State private var isEnabled = true
    @State private var appliesToAll = true
    @State private var selected: Set<UUID> = []
    @State private var seconds = 10.0
    @State private var message = AlertRule.defaultMessage
    @State private var didLoad = false

    private var amount: Int64? { MoneyFormatter.parse(amountText, currency: currency) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(text: $amountText, font: .system(size: 34, weight: .semibold, design: .rounded))
                } header: {
                    Text("Seuil")
                } footer: {
                    Text("Exemples : 5 000, 10 000, 30 000, 50 000 ou 100 000. Choisis le montant qui te correspond.")
                }
                Section {
                    Toggle("Seuil actif", isOn: $isEnabled)
                    Toggle("Toutes les dépenses", isOn: $appliesToAll)
                }
                if !appliesToAll {
                    Section("Catégories concernées") {
                        ForEach(categories) { category in
                            Button {
                                if selected.contains(category.uuid) { selected.remove(category.uuid) } else { selected.insert(category.uuid) }
                            } label: {
                                HStack {
                                    CategoryIcon(systemImage: category.symbolName, tint: category.color.color, size: 28)
                                    Text(category.name).foregroundStyle(RiseColor.ink)
                                    Spacer()
                                    if selected.contains(category.uuid) {
                                        Image(systemName: "checkmark").foregroundStyle(RiseColor.accent)
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    VStack(alignment: .leading) {
                        Text(seconds == 0 ? "Pas de délai" : "\(Int(seconds)) secondes avant de pouvoir continuer")
                        Slider(value: $seconds, in: 0...60, step: 5)
                    }
                    TextField("Message", text: $message, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("Moment de réflexion")
                }
            }
            .navigationTitle(rule == nil ? "Nouveau seuil" : "Modifier le seuil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save)
                        .disabled((amount ?? 0) <= 0 || (!appliesToAll && selected.isEmpty))
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        guard let rule else {
            // Par défaut, proposer la catégorie Paris sportifs si l'utilisateur restreint le seuil.
            if let betting = categories.first(where: { $0.role == .betting }) { selected = [betting.uuid] }
            return
        }
        amountText = MoneyFormatter.inputString(rule.amount, currency: currency)
        isEnabled = rule.isEnabled
        appliesToAll = rule.appliesToAllCategories
        selected = Set((rule.categories ?? []).map(\.uuid))
        seconds = Double(rule.reflectionSeconds)
        message = rule.message
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        let chosen = categories.filter { selected.contains($0.uuid) }
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = rule ?? AlertRule(amount: amount)
        target.amount = amount
        target.isEnabled = isEnabled
        target.appliesToAllCategories = appliesToAll
        target.categories = appliesToAll ? [] : chosen
        target.reflectionSeconds = Int(seconds)
        target.message = trimmed.isEmpty ? AlertRule.defaultMessage : trimmed
        if rule == nil { modelContext.insert(target) }
        try? modelContext.save()
        dismiss()
    }
}
