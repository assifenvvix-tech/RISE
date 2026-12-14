import SwiftUI

/// Champ de saisie d'un montant : clavier numérique, séparateurs de milliers, symbole de la devise.
struct AmountField: View {
    @Binding var text: String
    var prompt: String = "0"
    var font: Font = .system(size: 44, weight: .semibold, design: .rounded)

    @Environment(\.riseCurrency) private var currency
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            TextField(prompt, text: $text)
                .font(font)
                .monospacedDigit()
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .onChange(of: text) { _, newValue in
                    let formatted = MoneyFormatter.formatInput(newValue, currency: currency)
                    if formatted != newValue { text = formatted }
                }
                .fixedSize()
            Text(currency.symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(RiseColor.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Montant")
    }
}
