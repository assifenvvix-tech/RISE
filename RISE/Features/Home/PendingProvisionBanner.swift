import SwiftUI

/// Bandeau qui propose de confirmer le versement mensuel d'une provision.
struct PendingProvisionBanner: View {
    let item: PendingProvisionItem
    let onConfirm: () -> Void

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard(padding: RiseSpacing.s + 2) {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: "calendar.badge.clock", tint: RiseColor.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Réserve « \(item.name) »")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("Mettre de côté \(MoneyFormatter.string(item.amount, currency: currency)) ce mois")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
                Spacer(minLength: RiseSpacing.xs)
                Button("Verser", action: onConfirm)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(RiseColor.gold)
                    .controlSize(.small)
            }
        }
    }
}

#Preview {
    PendingProvisionBanner(item: PendingProvisionItem(id: UUID(), name: "Loyer", amount: 230_000)) {}
        .padding()
        .background(RiseColor.background)
}
