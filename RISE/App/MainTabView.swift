import SwiftUI

/// Les cinq rubriques de RISE.
enum AppTab: String, CaseIterable, Identifiable {
    case home, expenses, recovery, goals, analytics

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Accueil"
        case .expenses: "Dépenses"
        case .recovery: "Recovery"
        case .goals: "Objectifs"
        case .analytics: "Analyses"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .expenses: "list.bullet.rectangle"
        case .recovery: "arrow.up.heart"
        case .goals: "target"
        case .analytics: "chart.xyaxis.line"
        }
    }
}

/// Barre d'onglets. Chaque onglet possède sa propre pile de navigation.
struct MainTabView: View {
    @Bindable private var router = AppRouter.shared
    @State private var isShowingSettings = false
    @State private var isShowingHabitDemo = false

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeTab(isShowingSettings: $isShowingSettings)
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.systemImage) }
                .tag(AppTab.home)

            ExpensesTab()
                .tabItem { Label(AppTab.expenses.title, systemImage: AppTab.expenses.systemImage) }
                .tag(AppTab.expenses)

            RecoveryTab()
                .tabItem { Label(AppTab.recovery.title, systemImage: AppTab.recovery.systemImage) }
                .tag(AppTab.recovery)

            GoalsTab()
                .tabItem { Label(AppTab.goals.title, systemImage: AppTab.goals.systemImage) }
                .tag(AppTab.goals)

            AnalyticsTab()
                .tabItem { Label(AppTab.analytics.title, systemImage: AppTab.analytics.systemImage) }
                .tag(AppTab.analytics)
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $isShowingHabitDemo) {
            AddictionSetupView(preview: AddictionAnswers(
                addiction: .alcohol, frequency: .severalPerWeek, duration: .oneToThreeYears, amount: 10_000, period: .week, mode: .reduce
            ))
        }
        .onAppear {
            if let tab = LaunchOptions.initialTab { router.selectedTab = tab }
            if LaunchOptions.showSettings { isShowingSettings = true }
            if LaunchOptions.showHabitSetup { isShowingHabitDemo = true }
        }
    }
}

#Preview {
    MainTabView()
}
