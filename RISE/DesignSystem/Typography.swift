import SwiftUI

/// Typographie de RISE : SF Pro pour le texte, SF Pro Rounded à chiffres fixes pour les montants.
/// Toutes les tailles suivent la taille de texte choisie dans iOS (Dynamic Type).
extension Font {
    /// Montant principal d'un écran (solde restant).
    static let riseHero = Font.system(.largeTitle, design: .rounded, weight: .semibold).monospacedDigit()
    /// Montant d'une carte.
    static let riseAmount = Font.system(.title2, design: .rounded, weight: .semibold).monospacedDigit()
    /// Montant secondaire (tuiles, lignes).
    static let riseAmountSmall = Font.system(.headline, design: .rounded, weight: .semibold).monospacedDigit()
    /// Montant dans une liste.
    static let riseAmountRow = Font.system(.body, design: .rounded, weight: .medium).monospacedDigit()
    /// Titre de carte.
    static let riseCardTitle = Font.system(.subheadline, weight: .semibold)
    /// Libellé discret.
    static let riseLabel = Font.system(.footnote, weight: .medium)
}
