import SwiftUI

/// Mode d'affichage de l'onglet Dépenses.
enum ExpensesMode: String, CaseIterable, Identifiable {
    case history, budgets

    var id: Self { self }

    var label: String {
        switch self {
        case .history: "Opérations"
        case .budgets: "Budgets"
        }
    }
}

/// Onglet Dépenses. Les données réelles et la saisie sont branchées à l'étape 3.
struct ExpensesTab: View {
    @State private var period = AnalysisPeriod(.month)
    @State private var mode: ExpensesMode = LaunchOptions.expensesMode ?? .history

    var body: some View {
        NavigationStack {
            ExpensesView(
                snapshot: LaunchOptions.useDemoData ? DemoData.expenses : .empty,
                period: $period,
                mode: $mode
            )
        }
    }
}

/// Historique des opérations ou budgets par catégorie, pour une période choisie.
struct ExpensesView: View {
    let snapshot: ExpensesSnapshot
    @Binding var period: AnalysisPeriod
    @Binding var mode: ExpensesMode

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        List {
            Section {
                VStack(spacing: RiseSpacing.m) {
                    Picker("Affichage", selection: $mode) {
                        ForEach(ExpensesMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if mode == .history {
                        PeriodPicker(period: $period, granularities: [.day, .week, .month])
                    }

                    summary
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            switch mode {
            case .history: historySections
            case .budgets: budgetSection
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(RiseColor.background)
        .navigationTitle("Dépenses")
    }

    private var summary: some View {
        HStack(spacing: RiseSpacing.s) {
            RiseCard(padding: RiseSpacing.s + 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dépenses").font(.riseLabel).foregroundStyle(RiseColor.inkSecondary)
                    AmountText(minorUnits: snapshot.totalExpenses, font: .riseAmountSmall)
                }
            }
            RiseCard(padding: RiseSpacing.s + 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Revenus").font(.riseLabel).foregroundStyle(RiseColor.inkSecondary)
                    AmountText(minorUnits: snapshot.totalIncome, font: .riseAmountSmall, color: RiseColor.positive)
                }
            }
        }
    }

    @ViewBuilder
    private var historySections: some View {
        if snapshot.entries.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("Aucune opération", systemImage: "list.bullet.rectangle")
                } description: {
                    Text("Tes dépenses et revenus de la période apparaîtront ici.")
                }
                .listRowBackground(Color.clear)
            }
        } else {
            ForEach(snapshot.entriesByDay, id: \.day) { group in
                Section {
                    ForEach(group.entries) { EntryRow(entry: $0) }
                } header: {
                    Text(dayTitle(group.day))
                }
            }
        }
    }

    @ViewBuilder
    private var budgetSection: some View {
        if snapshot.budgets.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("Aucun budget", systemImage: "square.grid.2x2")
                } description: {
                    Text("Définis un budget mensuel par catégorie pour suivre ce qu'il te reste.")
                }
                .listRowBackground(Color.clear)
            }
        } else {
            Section("Ce mois-ci") {
                ForEach(snapshot.budgets) { CategoryBudgetRow(item: $0) }
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.rise
        if calendar.isDateInToday(day) { return "Aujourd'hui" }
        if calendar.isDateInYesterday(day) { return "Hier" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR")))
    }
}

#Preview {
    @Previewable @State var period = AnalysisPeriod(.month)
    @Previewable @State var mode = ExpensesMode.history
    NavigationStack {
        ExpensesView(snapshot: DemoData.expenses, period: $period, mode: $mode)
    }
}
