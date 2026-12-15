import SwiftData
import SwiftUI

/// Budget mensuel : revenu prévu, budgets par catégorie, provisions et reste prévisionnel.
struct BudgetSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.riseCurrency) private var currency
    @AppStorage(SettingsKey.plannedMonthlyIncome) private var plannedIncome = 0

    @Query(sort: \BudgetCategory.sortOrder) private var categories: [BudgetCategory]
    @Query private var budgetLines: [BudgetLine]
    @Query private var provisions: [Provision]
    @Query private var entries: [LedgerEntry]

    @State private var incomeText = ""
    @State private var editingCategory: BudgetCategory?
    @State private var isConfirmingExample = false

    private let builder = SnapshotBuilder()

    private var items: [CategoryBudgetItem] {
        builder.categoryBudgets(month: .now, entries: entries, categories: categories, budgetLines: budgetLines)
    }
    private var activeProvisions: [Provision] { provisions.filter { !$0.isArchived } }
    private var planned: Int64 {
        builder.calculator.plannedBudget(monthKey: builder.calendar.monthKey(for: .now), lines: budgetLines.compactMap(\.value), provisions: activeProvisions.map(\.value))
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Revenu mensuel prévu") {
                    HStack(spacing: 4) {
                        TextField("0", text: $incomeText)
                            .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .onChange(of: incomeText) { _, value in
                                let formatted = MoneyFormatter.formatInput(value, currency: currency)
                                if formatted != value { incomeText = formatted }
                                plannedIncome = Int(MoneyFormatter.parse(formatted, currency: currency) ?? 0)
                            }
                        Text(currency.symbol).foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                LabeledContent("Total prévu", value: MoneyFormatter.string(planned, currency: currency))
                LabeledContent("Reste prévisionnel") {
                    Text(MoneyFormatter.string(Int64(plannedIncome) - planned, currency: currency))
                        .foregroundStyle(Int64(plannedIncome) - planned < 0 ? RiseColor.critical : RiseColor.positive)
                        .monospacedDigit()
                }
            } footer: {
                Text("Total prévu = budgets des catégories + sommes mises de côté chaque mois.")
            }

            Section("Budgets par catégorie (ce mois-ci)") {
                ForEach(items) { item in
                    Button {
                        editingCategory = categories.first { $0.uuid == item.id }
                    } label: {
                        HStack {
                            CategoryIcon(systemImage: item.systemImage, tint: item.color.color, size: 30)
                            Text(item.name).foregroundStyle(RiseColor.ink)
                            Spacer()
                            Text(item.budget > 0 ? MoneyFormatter.string(item.budget, currency: currency) : "Aucun")
                                .foregroundStyle(item.budget > 0 ? RiseColor.ink : RiseColor.inkSecondary)
                                .monospacedDigit()
                        }
                    }
                }
            }

            Section {
                ForEach(activeProvisions) { provision in
                    LabeledContent(provision.name, value: "\(MoneyFormatter.string(provision.monthlyAmount, currency: currency)) / mois")
                }
                if activeProvisions.isEmpty {
                    Text("Rien de mis de côté. Commence depuis Argent, rubrique Objectifs.")
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            } header: {
                Text("Mis de côté chaque mois")
            }

            Section {
                Button("Appliquer le budget d'exemple") { isConfirmingExample = true }
            } footer: {
                Text("Revenus 1 000 000, loyer mis de côté 230 000, alimentation 240 000, électricité 35 000, eau 1 667, internet 15 000, carburant 120 000, pharmacie 20 000, imprévus 100 000.")
            }
        }
        .navigationTitle("Budget mensuel")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { incomeText = MoneyFormatter.inputString(Int64(plannedIncome), currency: currency) }
        .sheet(item: $editingCategory) { category in
            CategoryBudgetEditor(category: category).presentationDetents([.medium])
        }
        .confirmationDialog("Appliquer le budget d'exemple ?", isPresented: $isConfirmingExample, titleVisibility: .visible) {
            Button("Appliquer") {
                try? SeedDataService.applyExampleBudget(in: modelContext, currency: currency)
                incomeText = MoneyFormatter.inputString(Int64(UserDefaults.standard.integer(forKey: SettingsKey.plannedMonthlyIncome)), currency: currency)
            }
        } message: {
            Text("Les budgets de ce mois sont remplacés et une réserve « Loyer annuel » est créée. Tes opérations ne sont pas modifiées.")
        }
    }
}
