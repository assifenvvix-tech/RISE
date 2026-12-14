import SwiftUI

/// Onglet Objectifs. Création, versements et historique sont branchés à l'étape 3.
struct GoalsTab: View {
    var body: some View {
        NavigationStack {
            GoalsView(snapshot: LaunchOptions.useDemoData ? DemoData.goals : .empty)
        }
    }
}

/// Objectifs d'épargne et provisions.
struct GoalsView: View {
    let snapshot: GoalsSnapshot

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RiseSpacing.m) {
                RiseCard(padding: RiseSpacing.l) {
                    VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                        Text("Épargne dans tes objectifs")
                            .font(.riseLabel)
                            .foregroundStyle(RiseColor.inkSecondary)
                        AmountText(minorUnits: snapshot.totalSaved, font: .riseHero)
                    }
                }

                SectionHeader(title: "Objectifs")
                if snapshot.goals.isEmpty {
                    emptyCard("Crée un objectif : épargne de sécurité, voyage, voiture, logement…", systemImage: "target")
                } else {
                    ForEach(snapshot.goals) { GoalCard(goal: $0) }
                }

                SectionHeader(title: "Provisions")
                if snapshot.provisions.isEmpty {
                    emptyCard("Lisse une dépense future, comme le loyer annuel, en la mettant de côté chaque mois.", systemImage: "calendar.badge.clock")
                } else {
                    ForEach(snapshot.provisions) { ProvisionCard(provision: $0) }
                }
            }
            .padding(.horizontal, RiseSpacing.m)
            .padding(.bottom, RiseSpacing.xl)
        }
        .background(RiseColor.background)
        .navigationTitle("Objectifs")
    }

    private func emptyCard(_ text: String, systemImage: String) -> some View {
        RiseCard {
            HStack(spacing: RiseSpacing.s) {
                CategoryIcon(systemImage: systemImage)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }
}

/// Carte d'un objectif : anneau de progression, montants, date et effort mensuel.
struct GoalCard: View {
    let goal: GoalItem

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            HStack(spacing: RiseSpacing.m) {
                ProgressRing(progress: goal.progress, tint: goal.color.color, lineWidth: 6) {
                    Image(systemName: goal.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(goal.color.color)
                }
                .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(goal.name)
                            .font(.headline)
                            .foregroundStyle(RiseColor.ink)
                        Spacer()
                        Text("\(Int((goal.progress * 100).rounded())) %")
                            .font(.riseAmountSmall)
                            .foregroundStyle(RiseColor.ink)
                    }
                    Text("\(MoneyFormatter.string(goal.saved, currency: currency)) sur \(MoneyFormatter.string(goal.target, currency: currency))")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .monospacedDigit()
                    if let date = goal.targetDate {
                        Text(detailLine(date: date))
                            .font(.caption)
                            .foregroundStyle(goal.color.color)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func detailLine(date: Date) -> String {
        let when = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR")))
        if let monthly = goal.monthlyNeeded() {
            return "\(MoneyFormatter.string(monthly, currency: currency)) par mois jusqu'à \(when)"
        }
        return "Objectif atteint"
    }
}

/// Carte d'une provision : réserve, mensualité, échéance.
struct ProvisionCard: View {
    let provision: ProvisionItem

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(spacing: RiseSpacing.s) {
                    CategoryIcon(systemImage: provision.systemImage, tint: RiseColor.gold)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provision.name)
                            .font(.headline)
                            .foregroundStyle(RiseColor.ink)
                        Text("\(MoneyFormatter.string(provision.monthlyAmount, currency: currency)) par mois")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        AmountText(minorUnits: provision.reserve, font: .riseAmountSmall, color: provision.reserve < 0 ? RiseColor.warning : RiseColor.ink)
                        Text(provision.reserve < 0 ? "à reconstituer" : "en réserve")
                            .font(.caption2)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                }
                RiseProgressBar(value: provision.progress, tint: RiseColor.gold, height: 6)
                if let due = provision.dueDate {
                    Text("Prochaine échéance : \(due.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))) · \(MoneyFormatter.string(provision.totalAmount, currency: currency))")
                        .font(.caption)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { GoalsView(snapshot: DemoData.goals) }
}
