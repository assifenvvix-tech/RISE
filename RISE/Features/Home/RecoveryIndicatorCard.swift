import SwiftUI

/// Indicateur Recovery de l'Accueil : jours sans pari, palier suivant, envies surmontées, sommes évitées.
struct RecoveryIndicatorCard: View {
    let summary: RecoverySummary

    @Environment(\.riseCurrency) private var currency

    private var trendText: String? {
        guard summary.betSpendingLastMonth > 0 else { return nil }
        let change = Double(summary.betSpendingThisMonth - summary.betSpendingLastMonth) / Double(summary.betSpendingLastMonth)
        let percent = Int((change * 100).rounded())
        let noun = summary.addiction.spendingNoun
        if percent < 0 { return "\(noun) en baisse de \(-percent) % par rapport au mois dernier" }
        if percent == 0 { return "\(noun) stables par rapport au mois dernier" }
        return "\(noun) en hausse de \(percent) % : chaque jour est une nouvelle chance"
    }

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(spacing: RiseSpacing.m) {
                    ProgressRing(progress: summary.milestoneProgress, tint: RiseColor.recovery, lineWidth: 7) {
                        VStack(spacing: 0) {
                            Text("\(summary.daysWithoutBet)")
                                .font(.riseAmount)
                                .foregroundStyle(RiseColor.ink)
                            Text(summary.daysWithoutBet > 1 ? "jours" : "jour")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(RiseColor.inkSecondary)
                        }
                    }
                    .frame(width: 78, height: 78)

                    VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                        Text(summary.addiction.withoutLabel)
                            .font(.riseCardTitle)
                            .foregroundStyle(RiseColor.ink)
                        Text("Prochain palier : \(summary.nextMilestone) jours")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                        HStack(spacing: RiseSpacing.m) {
                            Label("\(summary.urgesOvercome)", systemImage: "hand.raised")
                                .accessibilityLabel("\(summary.urgesOvercome) envies surmontées")
                            Label(MoneyFormatter.compact(summary.avoidedAmount, currency: currency), systemImage: "leaf")
                                .accessibilityLabel("\(MoneyFormatter.string(summary.avoidedAmount, currency: currency)) évités")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(RiseColor.recovery)
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                }

                if let trendText {
                    Text(trendText)
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }
        }
    }
}

#Preview {
    RecoveryIndicatorCard(summary: HomeSnapshot.preview.recovery!)
        .padding()
        .background(RiseColor.background)
}
