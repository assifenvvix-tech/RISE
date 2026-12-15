import Foundation

/// Options de lancement utilisées pour les captures d'écran automatiques (compilation Debug uniquement).
/// Exemple : `-demoData YES -initialTab home -showSettings YES`.
enum LaunchOptions {
    #if DEBUG
    static var useDemoData: Bool { UserDefaults.standard.bool(forKey: "demoData") }
    static var initialTab: AppTab? { UserDefaults.standard.string(forKey: "initialTab").flatMap(AppTab.init(rawValue:)) }
    static var showSettings: Bool { UserDefaults.standard.bool(forKey: "showSettings") }
    static var expensesMode: ExpensesMode? { UserDefaults.standard.string(forKey: "expensesMode").flatMap(ExpensesMode.init(rawValue:)) }
    /// Tests d'interface : base en mémoire et réglages remis à zéro à chaque lancement.
    static var isUITesting: Bool { UserDefaults.standard.bool(forKey: "uiTesting") }
    static var showHabitSetup: Bool { UserDefaults.standard.bool(forKey: "showHabitSetup") }
    #else
    static let useDemoData = false
    static let initialTab: AppTab? = nil
    static let showSettings = false
    static let expensesMode: ExpensesMode? = nil
    static let isUITesting = false
    static let showHabitSetup = false
    #endif
}
