import SwiftUI

/// Petite tuile : icône, libellé, montant, et une ligne de détail facultative.
struct StatTile: View {
    let title: String
    let systemImage: String
    let amount: Int64
    var tint: Color = RiseColor.accent
    var detail: String? = nil

    var body: some View {
        RiseCard(padding: RiseSpacing.s + 2) {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(title)
                    .font(.riseLabel)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .lineLimit(1)
                AmountText(minorUnits: amount, font: .riseAmountSmall)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HStack {
        StatTile(title: "Épargne", systemImage: "banknote", amount: 450_000, detail: "+ 50 000 ce mois")
        StatTile(title: "Provisions", systemImage: "calendar.badge.clock", amount: 690_000, tint: RiseColor.gold)
    }
    .padding()
    .background(RiseColor.background)
}
