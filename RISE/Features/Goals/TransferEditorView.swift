import SwiftData
import SwiftUI

/// Saisie d'un mouvement lié à un objectif ou une provision :
/// versement / retrait d'épargne, versement / paiement de provision.
struct TransferEditorView: View {
    let kind: EntryKind
    var goal: SavingsGoal? = nil
    var provision: Provision? = nil
    var suggestedAmount: Int64? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @Query(filter: #Predicate<BudgetCategory> { $0.roleRaw == "savings" }) private var savingsCategories: [BudgetCategory]

    @State private var amountText = ""
    @State private var date = Date.now
    @State private var note = ""

    private var amount: Int64? { MoneyFormatter.parse(amountText, currency: currency) }

    private var title: String {
        switch kind {
        case .savingDeposit: "Verser"
        case .savingWithdrawal: "Retirer"
        case .provisionDeposit: "Mettre de côté"
        case .provisionPayment: "Payer la dépense"
        default: kind.label
        }
    }

    private var explanation: String {
        switch kind {
        case .savingDeposit: "L'argent versé s'ajoute à l'objectif et à ton épargne totale."
        case .savingWithdrawal: "Le retrait diminue l'objectif et ton épargne totale."
        case .provisionDeposit: "Ce versement compte dans le budget du mois et alimente la réserve."
        case .provisionPayment: "Le paiement sort de la réserve. Il n'est pas compté une deuxième fois dans les dépenses du mois."
        default: ""
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(text: $amountText)
                        .padding(.vertical, RiseSpacing.s)
                } footer: {
                    Text(explanation)
                }
                Section {
                    LabeledContent("Pour", value: goal?.name ?? provision?.name ?? "")
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Note (facultatif)", text: $note)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save).disabled((amount ?? 0) <= 0)
                }
            }
            .onAppear {
                if amountText.isEmpty, let suggestedAmount {
                    amountText = MoneyFormatter.inputString(suggestedAmount, currency: currency)
                }
            }
        }
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        if let provision, kind == .provisionPayment {
            ProvisionActions.pay(provision, amount: amount, date: date, in: modelContext)
        } else {
            let entry = LedgerEntry(
                amount: amount, kind: kind, date: date,
                title: goal?.name ?? provision?.name ?? "",
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                category: goal != nil ? savingsCategories.first : nil,
                goal: goal, provision: provision
            )
            modelContext.insert(entry)
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}
