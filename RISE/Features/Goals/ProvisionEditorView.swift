import SwiftData
import SwiftUI

/// Création ou modification d'une provision (dépense future lissée chaque mois).
struct ProvisionEditorView: View {
    let provision: Provision?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var name = ""
    @State private var symbol = "house"
    @State private var totalText = ""
    @State private var monthlyText = ""
    @State private var dueDate = Calendar.rise.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var recurrence: ProvisionRecurrence = .yearly
    @State private var autoDeposit = true
    @State private var didLoad = false

    private let calendar = Calendar.rise

    private var total: Int64? { MoneyFormatter.parse(totalText, currency: currency) }
    private var monthly: Int64? { MoneyFormatter.parse(monthlyText, currency: currency) }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (total ?? 0) > 0 && (monthly ?? 0) > 0 }

    /// Mensualité suggérée : montant ÷ nombre de mois restants avant l'échéance (12 pour une dépense annuelle).
    private var suggestedMonthly: Int64? {
        guard let total, total > 0 else { return nil }
        let months: Int
        if recurrence == .yearly {
            months = 12
        } else {
            months = max(calendar.dateComponents([.month], from: calendar.startOfMonth(for: .now), to: calendar.startOfMonth(for: dueDate)).month ?? 1, 1)
        }
        return (total + Int64(months) - 1) / Int64(months)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") {
                    TextField("Ex. loyer annuel, scolarité, assurance", text: $name)
                }
                Section {
                    LabeledContent("Montant de la dépense") {
                        amountInput($totalText)
                    }
                    Picker("Récurrence", selection: $recurrence) {
                        ForEach(ProvisionRecurrence.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    DatePicker("Prochaine échéance", selection: $dueDate, displayedComponents: .date)
                }
                Section {
                    LabeledContent("Mensualité") {
                        amountInput($monthlyText)
                    }
                    if let suggestedMonthly, monthly != suggestedMonthly {
                        Button("Utiliser \(MoneyFormatter.string(suggestedMonthly, currency: currency)) par mois") {
                            monthlyText = MoneyFormatter.inputString(suggestedMonthly, currency: currency)
                        }
                    }
                    Toggle("Mettre de côté automatiquement chaque mois", isOn: $autoDeposit)
                } footer: {
                    Text("Sans versement automatique, RISE te propose la mensualité sur l'Accueil en début de mois.")
                }
                Section("Icône") {
                    SymbolPicker(selection: $symbol, tint: RiseColor.gold)
                }
            }
            .navigationTitle(provision == nil ? "Mettre de côté" : "Modifier la réserve")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save).disabled(!canSave) }
            }
            .onAppear(perform: load)
        }
    }

    private func amountInput(_ text: Binding<String>) -> some View {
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

    private func load() {
        guard !didLoad, let provision else { return }
        didLoad = true
        name = provision.name
        symbol = provision.symbolName
        totalText = MoneyFormatter.inputString(provision.totalAmount, currency: currency)
        monthlyText = MoneyFormatter.inputString(provision.monthlyAmount, currency: currency)
        if let due = provision.dueDate { dueDate = due }
        recurrence = provision.recurrence
        autoDeposit = provision.autoDeposit
    }

    private func save() {
        guard let total, let monthly, total > 0, monthly > 0 else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let provision {
            provision.name = trimmed
            provision.symbolName = symbol
            provision.totalAmount = total
            provision.monthlyAmount = monthly
            provision.dueDate = dueDate
            provision.recurrence = recurrence
            provision.autoDeposit = autoDeposit
        } else {
            let newProvision = Provision(name: trimmed, symbolName: symbol, totalAmount: total, monthlyAmount: monthly, dueDate: dueDate, recurrence: recurrence, startMonth: calendar.monthKey(for: .now))
            newProvision.autoDeposit = autoDeposit
            modelContext.insert(newProvision)
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}
