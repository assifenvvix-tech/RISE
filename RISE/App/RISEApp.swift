import SwiftUI

@main
struct RISEApp: App {
    @AppStorage("appearance") private var appearance: AppearancePreference = .system
    @AppStorage("currencyCode") private var currencyCode: String = Currency.default.code

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.riseCurrency, Currency.with(code: currencyCode))
                .preferredColorScheme(appearance.colorScheme)
                .tint(RiseColor.accent)
        }
    }
}
