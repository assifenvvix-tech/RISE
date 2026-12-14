import SwiftUI

/// Onglet Recovery. Le parcours (envie, saisie de mise, historique, partage) est branché à l'étape 3.
struct RecoveryTab: View {
    var body: some View {
        NavigationStack {
            RecoveryView(snapshot: LaunchOptions.useDemoData ? DemoData.recovery : .empty)
        }
    }
}

/// Tableau de bord du parcours de réduction des paris.
struct RecoveryView: View {
    let snapshot: RecoverySnapshot
    var onUrge: () -> Void = {}

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                streakCard

                Button(action: onUrge) {
                    Label("J'ai envie de parier", systemImage: "hand.raised.fill")
                }
                .buttonStyle(RisePrimaryButtonStyle(tint: RiseColor.recovery))
                .accessibilityHint("Ouvre une pause guidée pour traverser l'envie")

                LazyVGrid(columns: [GridItem(.flexible(), spacing: RiseSpacing.s), GridItem(.flexible())], spacing: RiseSpacing.s) {
                    metricTile(title: "Envies surmontées", value: "\(snapshot.summary.urgesOvercome) sur \(snapshot.urgesTotal)", systemImage: "hand.raised")
                    metricTile(title: "Argent gardé", value: MoneyFormatter.string(snapshot.summary.avoidedAmount, currency: currency), systemImage: "leaf")
                    metricTile(title: "Mises ce mois", value: MoneyFormatter.string(snapshot.summary.betSpendingThisMonth, currency: currency), systemImage: "sportscourt")
                    metricTile(title: "Plus longue série", value: "\(snapshot.longestStreak) jours", systemImage: "flame")
                }

                if let limit = snapshot.weeklyLimit {
                    weeklyLimitCard(limit: limit)
                }

                journal
                tools
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle("Recovery")
    }

    private var streakCard: some View {
        RiseCard(padding: RiseSpacing.l) {
            HStack(spacing: RiseSpacing.l) {
                ProgressRing(progress: snapshot.summary.milestoneProgress, tint: RiseColor.recovery, lineWidth: 10) {
                    VStack(spacing: 0) {
                        Text("\(snapshot.summary.daysWithoutBet)")
                            .font(.riseHero)
                            .foregroundStyle(RiseColor.ink)
                        Text(snapshot.summary.daysWithoutBet > 1 ? "jours" : "jour")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                    Text("Sans pari")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("Prochain palier : \(snapshot.summary.nextMilestone) jours")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(RiseColor.recovery)
                    Text(snapshot.encouragement)
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func metricTile(title: String, value: String, systemImage: String) -> some View {
        RiseCard(padding: RiseSpacing.s + 2) {
            VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(RiseColor.recovery)
                Text(title)
                    .font(.riseLabel)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.riseAmountSmall)
                    .foregroundStyle(RiseColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func weeklyLimitCard(limit: Int64) -> some View {
        let ratio = limit > 0 ? Double(snapshot.betSpendingThisWeek) / Double(limit) : 0
        return RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                HStack {
                    Text("Limite de la semaine")
                        .font(.riseCardTitle)
                        .foregroundStyle(RiseColor.ink)
                    Spacer()
                    Text("\(MoneyFormatter.string(snapshot.betSpendingThisWeek, currency: currency)) / \(MoneyFormatter.string(limit, currency: currency))")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                }
                RiseProgressBar(value: ratio, tint: ratio >= 1 ? RiseColor.warning : RiseColor.recovery, height: 6)
            }
        }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Journal")
            RiseCard {
                if snapshot.events.isEmpty {
                    Text("Tes envies surmontées, tes paliers et tes reprises apparaîtront ici.")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)
                } else {
                    VStack(alignment: .leading, spacing: RiseSpacing.m) {
                        ForEach(snapshot.events.prefix(4)) { event in
                            eventRow(event)
                        }
                    }
                }
            }
        }
    }

    private func eventRow(_ event: RecoveryEvent) -> some View {
        let (symbol, tint): (String, Color) = switch event.kind {
        case .urgeOvercome: ("hand.raised.fill", RiseColor.recovery)
        case .milestone: ("star.fill", RiseColor.gold)
        case .bet: ("arrow.uturn.backward", RiseColor.inkSecondary)
        }
        return HStack(alignment: .top, spacing: RiseSpacing.s) {
            CategoryIcon(systemImage: symbol, tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RiseColor.ink)
                Text(event.detail)
                    .font(.footnote)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(event.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))
                .font(.caption)
                .foregroundStyle(RiseColor.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.xs) {
            SectionHeader(title: "Outils")
            RiseCard(padding: 0) {
                VStack(spacing: 0) {
                    toolRow("Noter une mise", systemImage: "plus.circle")
                    Divider().padding(.leading, 56)
                    toolRow("Périodes à risque", systemImage: "clock.badge.exclamationmark")
                    Divider().padding(.leading, 56)
                    toolRow("Mon plan", systemImage: "list.bullet.clipboard")
                    Divider().padding(.leading, 56)
                    toolRow("Partager un bilan", systemImage: "person.2")
                    Divider().padding(.leading, 56)
                    toolRow("Bloquer les sites de paris", systemImage: "hand.raised.slash")
                }
            }
        }
    }

    private func toolRow(_ title: String, systemImage: String) -> some View {
        HStack(spacing: RiseSpacing.s) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(RiseColor.recovery)
                .frame(width: 28)
            Text(title)
                .font(.body)
                .foregroundStyle(RiseColor.ink)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(RiseColor.inkSecondary.opacity(0.6))
        }
        .padding(.horizontal, RiseSpacing.m)
        .padding(.vertical, RiseSpacing.s + 2)
    }
}

#Preview {
    NavigationStack { RecoveryView(snapshot: DemoData.recovery) }
}
