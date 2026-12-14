import SwiftUI

/// Ligne d'opération : icône de catégorie, libellé, catégorie, montant signé.
struct EntryRow: View {
    let entry: EntryItem

    @Environment(\.riseCurrency) private var currency

    private var amountColor: Color {
        entry.kind == .income ? RiseColor.positive : RiseColor.ink
    }

    var body: some View {
        HStack(spacing: RiseSpacing.s) {
            CategoryIcon(systemImage: entry.systemImage, tint: entry.color.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(RiseColor.ink)
                    .lineLimit(1)
                Text(entry.kind == .expense || entry.kind == .income ? entry.categoryName : "\(entry.kind.label) · \(entry.categoryName)")
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: RiseSpacing.xs)
            Text(MoneyFormatter.string(entry.amount * entry.kind.sign, currency: currency, showSign: true))
                .font(.riseAmountRow)
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
