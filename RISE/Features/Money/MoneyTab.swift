import SwiftUI

/// Les quatre rubriques de l'onglet Argent.
enum MoneySection: String, CaseIterable, Identifiable {
    case operations, budgets, goals, review

    var id: Self { self }

    var label: String {
        switch self {
        case .operations: "Opérations"
        case .budgets: "Budgets"
        case .goals: "Objectifs"
        case .review: "Bilan"
        }
    }
}

/// Onglet Argent : opérations, budgets, objectifs et bilan réunis derrière un seul sélecteur.
struct MoneyTab: View {
    @State private var section: MoneySection = LaunchOptions.moneySection ?? .operations
    @State private var expensesPeriod = AnalysisPeriod(.month)
    @State private var reviewPeriod = AnalysisPeriod(.month)
    let router = AppRouter.shared

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Argent")
                .safeAreaInset(edge: .top, spacing: 0) {
                    Picker("Rubrique", selection: $section) {
                        ForEach(MoneySection.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, RiseSpacing.m)
                    .padding(.vertical, RiseSpacing.xs)
                    .background(RiseColor.background)
                }
        }
        .onChange(of: router.pending, initial: true) { _, _ in
            switch router.pending {
            case .addEntry:
                // L'écran des opérations consomme lui-même l'action pour ouvrir la saisie.
                section = .operations
            case .budgets:
                _ = router.consume(.budgets)
                expensesPeriod = AnalysisPeriod(.month)
                section = .budgets
            case .expenses:
                _ = router.consume(.expenses)
                section = .operations
            case .goals:
                _ = router.consume(.goals)
                section = .goals
            case .analytics:
                _ = router.consume(.analytics)
                section = .review
            default:
                break
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .operations, .budgets:
            let mode = Binding<ExpensesMode>(
                get: { section == .budgets ? .budgets : .history },
                set: { section = $0 == .budgets ? .budgets : .operations }
            )
            if LaunchOptions.useDemoData {
                ExpensesView(snapshot: DemoData.expenses, period: $expensesPeriod, mode: mode, showsModePicker: false)
            } else {
                ExpensesScreen(period: $expensesPeriod, mode: mode)
            }
        case .goals:
            if LaunchOptions.useDemoData {
                GoalsView(snapshot: DemoData.goals)
            } else {
                GoalsScreen()
            }
        case .review:
            if LaunchOptions.useDemoData {
                AnalyticsView(snapshot: DemoData.analytics, period: $reviewPeriod)
            } else {
                AnalyticsScreen(period: $reviewPeriod)
            }
        }
    }
}
