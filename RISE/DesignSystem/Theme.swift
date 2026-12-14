import SwiftUI

/// Couleurs de RISE. Chaque couleur a une variante claire et une variante sombre
/// définies dans Assets.xcassets.
enum RiseColor {
    static let background = Color("RiseBackground")
    static let surface = Color("RiseSurface")
    static let surfaceMuted = Color("RiseSurfaceMuted")
    static let ink = Color("RiseInk")
    static let inkSecondary = Color("RiseInkSecondary")
    static let separator = Color("RiseSeparator")
    static let accent = Color("RiseAccent")
    static let positive = Color("RisePositive")
    static let warning = Color("RiseWarning")
    static let critical = Color("RiseCritical")
    static let recovery = Color("RiseRecovery")
    static let gold = Color("RiseGold")
    /// Texte posé sur une couleur pleine (blanc en clair, quasi noir en sombre, pour garder le contraste).
    static let onTint = Color("RiseOnTint")

    /// Couleur d'une jauge selon son taux d'utilisation (budget consommé).
    static func usage(_ ratio: Double) -> Color {
        switch ratio {
        case ..<0.8: positive
        case ...1.0: warning
        default: critical
        }
    }
}

/// Espacements sur une grille de 4 points.
enum RiseSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Rayons d'arrondi.
enum RiseRadius {
    static let card: CGFloat = 22
    static let control: CGFloat = 14
    static let chip: CGFloat = 10
}

/// Préférence d'apparence choisie dans les réglages.
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var label: String {
        switch self {
        case .system: "Automatique"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Devise dans l'environnement SwiftUI

private struct CurrencyKey: EnvironmentKey {
    static let defaultValue = Currency.default
}

extension EnvironmentValues {
    /// Devise de l'utilisateur, injectée à la racine de l'app.
    var riseCurrency: Currency {
        get { self[CurrencyKey.self] }
        set { self[CurrencyKey.self] = newValue }
    }
}

/// Couleurs proposées pour les catégories (choisies par l'utilisateur à l'étape 3).
enum CategoryColorToken: String, CaseIterable, Identifiable, Codable, Sendable {
    case emerald, gold, indigo, coral, sky, plum, teal, amber, slate, pink

    var id: Self { self }

    var color: Color {
        switch self {
        case .emerald: RiseColor.accent
        case .gold: RiseColor.gold
        case .indigo: RiseColor.recovery
        case .coral: Color(red: 0.85, green: 0.42, blue: 0.36)
        case .sky: Color(red: 0.27, green: 0.56, blue: 0.85)
        case .plum: Color(red: 0.58, green: 0.38, blue: 0.70)
        case .teal: Color(red: 0.18, green: 0.62, blue: 0.66)
        case .amber: RiseColor.warning
        case .slate: Color(red: 0.45, green: 0.50, blue: 0.56)
        case .pink: Color(red: 0.86, green: 0.40, blue: 0.58)
        }
    }
}
