import SwiftUI

/// Affiche un montant dans la devise de l'utilisateur, avec animation des chiffres.
struct AmountText: View {
    let minorUnits: Int64
    var font: Font = .riseAmount
    var showSign = false
    var color: Color = RiseColor.ink

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        Text(MoneyFormatter.string(minorUnits, currency: currency, showSign: showSign))
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText(value: Double(minorUnits)))
            .accessibilityLabel(MoneyFormatter.string(minorUnits, currency: currency, showSign: showSign))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        AmountText(minorUnits: 238_333, font: .riseHero)
        AmountText(minorUnits: -12_500, color: RiseColor.critical)
        AmountText(minorUnits: 1_000_000, font: .riseAmountSmall, showSign: true, color: RiseColor.positive)
    }
    .padding()
}
