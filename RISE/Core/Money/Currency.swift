import Foundation

/// Devise utilisée pour afficher et saisir les montants.
/// Les montants sont toujours stockés en entiers, dans la plus petite unité de la devise
/// (1 FCFA, 1 centime d'euro), pour éviter toute erreur d'arrondi.
struct Currency: Identifiable, Hashable, Codable, Sendable {
    let code: String
    let symbol: String
    let name: String
    let fractionDigits: Int

    var id: String { code }

    /// Multiplicateur entre l'unité principale et la plus petite unité (1 pour le FCFA, 100 pour l'euro).
    var minorUnitsPerMajor: Int64 {
        var result: Int64 = 1
        for _ in 0..<fractionDigits { result *= 10 }
        return result
    }

    static let xof = Currency(code: "XOF", symbol: "FCFA", name: "Franc CFA — Afrique de l'Ouest (XOF)", fractionDigits: 0)
    static let xaf = Currency(code: "XAF", symbol: "FCFA", name: "Franc CFA — Afrique centrale (XAF)", fractionDigits: 0)
    static let eur = Currency(code: "EUR", symbol: "€", name: "Euro (EUR)", fractionDigits: 2)
    static let usd = Currency(code: "USD", symbol: "$", name: "Dollar américain (USD)", fractionDigits: 2)
    static let gbp = Currency(code: "GBP", symbol: "£", name: "Livre sterling (GBP)", fractionDigits: 2)
    static let cad = Currency(code: "CAD", symbol: "$ CA", name: "Dollar canadien (CAD)", fractionDigits: 2)
    static let chf = Currency(code: "CHF", symbol: "CHF", name: "Franc suisse (CHF)", fractionDigits: 2)
    static let mad = Currency(code: "MAD", symbol: "DH", name: "Dirham marocain (MAD)", fractionDigits: 2)
    static let gnf = Currency(code: "GNF", symbol: "GNF", name: "Franc guinéen (GNF)", fractionDigits: 0)
    static let ngn = Currency(code: "NGN", symbol: "₦", name: "Naira nigérian (NGN)", fractionDigits: 2)
    static let ghs = Currency(code: "GHS", symbol: "GH₵", name: "Cedi ghanéen (GHS)", fractionDigits: 2)
    static let cdf = Currency(code: "CDF", symbol: "FC", name: "Franc congolais (CDF)", fractionDigits: 2)

    /// Devises proposées dans les réglages. XOF est la devise par défaut.
    static let all: [Currency] = [.xof, .xaf, .eur, .usd, .gbp, .cad, .chf, .mad, .gnf, .ngn, .ghs, .cdf]

    static let `default` = Currency.xof

    static func with(code: String) -> Currency {
        all.first { $0.code == code } ?? .default
    }
}
