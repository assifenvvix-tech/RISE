import SwiftData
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

/// Onglet Dépenses : historique, saisie et budgets par catégorie, branchés sur SwiftData.
struct ExpensesTab: View {
    @State private var period = AnalysisPeriod(.month)
    @State private var mode: ExpensesMode = LaunchOptions.expensesMode ?? .history
    private var router = AppRouter.shared

    var body: some View {
        NavigationStack {
            if LaunchOptions.useDemoData {
                ExpensesView(snapshot: DemoData.expenses, period: $period, mode: $mode)
            } else {
                ExpensesScreen(period: $period, mode: $mode)
            }
        }
        .onChange(of: router.pending, initial: true) { _, _ in
            if router.consume(.budgets) {
                mode = .budgets
                period = AnalysisPeriod(.month)
            } else if router.consume(.expenses) {
                mode = .history
            }
        }
    }
}

/// Version branchée sur les données : lit SwiftData et ouvre les éditeurs.
private struct ExpensesScreen: View {
    @Binding var period: AnalysisPeriod
    @Binding var mode: ExpensesMode

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \BudgetCategory.sortOrder) private var categories: [BudgetCategory]
    @Query private var budgetLines: [BudgetLine]

    @State private var editor: EditorTarget?
    @State private var budgetCategory: BudgetCategory?
    private var router = AppRouter.shared

    var body: some View {
        ExpensesView(
            snapshot: SnapshotBuilder().expenses(period: period, entries: entries, categories: categories, budgetLines: budgetLines),
            period: $period,
            mode: $mode,
            onAdd: { editor = .new },
            onSelectEntry: { id in
                if let entry = entries.first(where: { $0.uuid == id }) { editor = .edit(entry) }
            },
            onDeleteEntry: { id in
                if let entry = entries.first(where: { $0.uuid == id }) {
                    modelContext.delete(entry)
                    try? modelContext.save()
                }
            },
            onSelectBudget: { id in
                budgetCategory = categories.first { $0.uuid == id }
            }
        )
        .sheet(item: $editor) { target in
            switch target {
            case .new: EntryEditorView(entry: nil)
            case .edit(let entry): EntryEditorView(entry: entry)
            }
        }
        .sheet(item: $budgetCategory) { category in
            CategoryBudgetEditor(category: category)
                .presentationDetents([.medium])
        }
        .onChange(of: router.pending, initial: true) { _, _ in
            if router.consume(.addEntry) {
                mode = .history
                editor = .new
            }
        }
    }
}

/// Cible de l'éditeur d'opération.
enum EditorTarget: Identifiable {
    case new
    case edit(LedgerEntry)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let entry): entry.uuid.uuidString
        }
    }
}

/// Historique des opérations ou budgets par catégorie, pour une période choisie.
struct ExpensesView: View {
    let snapshot: ExpensesSnapshot
    @Binding var period: AnalysisPeriod
    @Binding var mode: ExpensesMode
    var onAdd: (() -> Void)? = nil
    var onSelectEntry: (UUID) -> Void = { _ in }
    var onDeleteEntry: (UUID) -> Void = { _ in }
    var onSelectBudget: (UUID) -> Void = { _ in }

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
        .toolbar {
            if let onAdd {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: onAdd) {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Ajouter une opération")
                }
            }
        }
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
                    Text("Touche + pour enregistrer une dépense ou un revenu.")
                }
                .listRowBackground(Color.clear)
            }
        } else {
            ForEach(snapshot.entriesByDay, id: \.day) { group in
                Section {
                    ForEach(group.entries) { item in
                        Button { onSelectEntry(item.id) } label: { EntryRow(entry: item) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Supprimer", role: .destructive) { onDeleteEntry(item.id) }
                            }
                    }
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
                ForEach(snapshot.budgets) { item in
                    Button { onSelectBudget(item.id) } label: { CategoryBudgetRow(item: item) }
                        .buttonStyle(.plain)
                }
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
