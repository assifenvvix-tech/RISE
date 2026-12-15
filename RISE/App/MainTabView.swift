import SwiftUI

/// Les trois rubriques de RISE.
enum AppTab: String, CaseIterable, Identifiable {
    case home, money, recovery

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Accueil"
        case .money: "Argent"
        case .recovery: "Recovery"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .money: "banknote"
        case .recovery: "arrow.up.heart"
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

            MoneyTab()
                .tabItem { Label(AppTab.money.title, systemImage: AppTab.money.systemImage) }
                .tag(AppTab.money)

            RecoveryTab()
                .tabItem { Label(AppTab.recovery.title, systemImage: AppTab.recovery.systemImage) }
                .tag(AppTab.recovery)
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
