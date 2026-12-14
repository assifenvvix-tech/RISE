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
        let integerPart = cleaned.split(separator: ".", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard integerPart.drop(while: { $0 == "0" }).count <= maxIntegerDigits else { return nil }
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

    /// Plus grand montant saisissable : 999 999 999 999 (12 chiffres). Les totaux restent ainsi
    /// très loin de la limite des entiers 64 bits, même avec des dizaines de milliers d'opérations.
    static let maxIntegerDigits = 12

    /// Reformate une saisie en cours (« 230000 » devient « 230 000 ») sans changer sa valeur.
    static func formatInput(_ text: String, currency: Currency) -> String {
        var integerDigits = ""
        var fraction: String?
        for character in text {
            if character.isASCII && character.isNumber {
                if fraction != nil {
                    if fraction!.count < currency.fractionDigits { fraction!.append(character) }
                } else {
                    integerDigits.append(character)
                }
            } else if (character == "," || character == ".") && currency.fractionDigits > 0 && fraction == nil {
                fraction = ""
            }
        }
        while integerDigits.count > 1 && integerDigits.hasPrefix("0") { integerDigits.removeFirst() }
        if integerDigits.count > maxIntegerDigits { integerDigits = String(integerDigits.prefix(maxIntegerDigits)) }
        var grouped = ""
        for (index, character) in integerDigits.reversed().enumerated() {
            if index > 0 && index % 3 == 0 { grouped.append("\u{202F}") }
            grouped.append(character)
        }
        grouped = String(grouped.reversed())
        if let fraction {
            return (grouped.isEmpty ? "0" : grouped) + "," + fraction
        }
        return grouped
    }

    /// Texte de saisie correspondant à un montant existant (pour la modification).
    static func inputString(_ minorUnits: Int64, currency: Currency) -> String {
        guard minorUnits > 0 else { return "" }
        return formatInput(number(minorUnits, currency: currency), currency: currency)
    }
}
