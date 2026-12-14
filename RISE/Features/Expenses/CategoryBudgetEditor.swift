import SwiftData
import SwiftUI

/// Définit le budget mensuel d'une catégorie à partir du mois en cours.
/// Les mois précédents gardent leur ancien budget (historique « prévu vs réel » préservé).
struct CategoryBudgetEditor: View {
    let category: BudgetCategory

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency

    @State private var amountText = ""
    private let calculator = BudgetCalculator()

    private var monthKey: String { calculator.calendar.monthKey(for: .now) }

    private var currentAmount: Int64 {
        calculator.budgetAmount(categoryID: category.uuid, monthKey: monthKey, lines: (category.budgetLines ?? []).compactMap(\.value))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: RiseSpacing.s) {
                        CategoryIcon(systemImage: category.symbolName, tint: category.color.color)
                        Text(category.name).font(.headline)
                    }
                    .listRowBackground(Color.clear)
                }
                Section {
                    AmountField(text: $amountText)
                        .padding(.vertical, RiseSpacing.s)
                } footer: {
                    Text("Budget mensuel appliqué à partir de ce mois. Laisse vide ou 0 pour ne pas suivre de budget sur cette catégorie.")
                }
            }
            .navigationTitle("Budget mensuel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save) }
            }
            .onAppear { amountText = MoneyFormatter.inputString(currentAmount, currency: currency) }
        }
    }

    private func save() {
        let amount = MoneyFormatter.parse(amountText, currency: currency) ?? 0
        if let line = (category.budgetLines ?? []).first(where: { $0.startMonth == monthKey }) {
            line.amount = amount
        } else {
            modelContext.insert(BudgetLine(amount: amount, startMonth: monthKey, category: category))
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}
