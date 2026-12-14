import Foundation

/// Mise en forme et lecture des montants (« 230 000 FCFA », « 12,50 € »).
enum MoneyFormatter {
    private static let locale = Locale(identifier: "fr_FR")

    private static func numberFormatter(fractionDigits: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = .halfEven
        return formatter
    }

    /// Convertit un montant en plus petite unité vers sa valeur décimale.
    static func decimalValue(_ minorUnits: Int64, currency: Currency) -> Decimal {
        Decimal(minorUnits) / Decimal(currency.minorUnitsPerMajor)
    }

    /// Montant seul, sans symbole (« 230 000 »).
    static func number(_ minorUnits: Int64, currency: Currency) -> String {
        let value = decimalValue(minorUnits, currency: currency) as NSDecimalNumber
        return numberFormatter(fractionDigits: currency.fractionDigits).string(from: value) ?? "\(minorUnits)"
    }

    /// Montant avec symbole (« 230 000 FCFA »). `showSign` ajoute « + » aux montants positifs.
    static func string(_ minorUnits: Int64, currency: Currency, showSign: Bool = false) -> String {
        let magnitude = minorUnits == Int64.min ? Int64.max : abs(minorUnits)
        let body = number(magnitude, currency: currency) + "\u{00A0}" + currency.symbol
        if minorUnits < 0 { return "−\u{2009}" + body }
        if showSign && minorUnits > 0 { return "+\u{2009}" + body }
        return body
    }

    /// Version courte pour les axes de graphiques (« 230 k », « 1,2 M »).
    static func compact(_ minorUnits: Int64, currency: Currency) -> String {
        let value = NSDecimalNumber(decimal: decimalValue(minorUnits, currency: currency)).doubleValue
        let absValue = Swift.abs(value)
        let formatter = numberFormatter(fractionDigits: 0)
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 0
        switch absValue {
        case 1_000_000...:
            return (formatter.string(from: NSNumber(value: value / 1_000_000)) ?? "") + "\u{00A0}M"
        case 1_000...:
            return (formatter.string(from: NSNumber(value: value / 1_000)) ?? "") + "\u{00A0}k"
        default:
            return formatter.string(from: NSNumber(value: value)) ?? ""
        }
    }

    /// Lit une saisie utilisateur (« 230 000 », « 12,5 ») et renvoie le montant en plus petite unité.
    /// Renvoie `nil` si la saisie est vide, invalide ou négative.
    static func parse(_ text: String, currency: Currency) -> Int64? {
        var cleaned = ""
        var seenSeparator = false
        for character in text {
            if character.isASCII && character.isNumber {
                cleaned.append(character)
            } else if (character == "," || character == ".") && !seenSeparator && currency.fractionDigits > 0 {
                cleaned.append(".")
                seenSeparator = true
            }
        }
        guard !cleaned.isEmpty, cleaned != ".", let decimal = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        var scaled = decimal * Decimal(currency.minorUnitsPerMajor)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        let number = NSDecimalNumber(decimal: rounded)
        guard number.compare(NSDecimalNumber(value: Int64.max)) != .orderedDescending else { return nil }
        return number.int64Value
    }
}
