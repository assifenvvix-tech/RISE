import Foundation

extension SnapshotBuilder {
    func recovery(entries: [LedgerEntry], urges: [UrgeLog], plan: RecoveryPlan?, now: Date = .now) -> RecoverySnapshot {
        let betValues = bets(from: entries)
        let urgeValues = urges.map(\.value)
        guard let start = recoveryStart(plan: plan, bets: betValues, urges: urgeValues) else { return .empty }
        let stats = RecoveryStatsService(calendar: calendar)
        let currency = Currency.with(code: UserDefaults.standard.string(forKey: SettingsKey.currencyCode) ?? Currency.default.code)

        var events: [RecoveryEvent] = []
        for urge in urges {
            if urge.outcome == .resisted {
                var detail = urge.alternative.isEmpty ? "Tu as laissé passer l'envie." : "\(urge.alternative)."
                if urge.avoidedAmount > 0 { detail += " \(MoneyFormatter.string(urge.avoidedAmount, currency: currency)) gardés." }
                events.append(RecoveryEvent(id: urge.uuid, date: urge.date, kind: .urgeOvercome, title: "Envie surmontée", detail: detail))
            }
        }
        for entry in entries where entry.kind == .expense && entry.category?.role == .betting {
            events.append(RecoveryEvent(
                id: entry.uuid, date: entry.date, kind: .bet, title: "Reprise du parcours",
                detail: "Une mise de \(MoneyFormatter.string(entry.amount, currency: currency)). Le compteur repart, tes progrès restent."
            ))
        }
        for milestone in stats.reachedMilestones(bets: betValues, start: start, now: now) where milestone.days > 0 {
            events.append(RecoveryEvent(
                id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", milestone.days)) ?? UUID(),
                date: milestone.date, kind: .milestone,
                title: "Palier atteint : \(milestone.days) jour\(milestone.days > 1 ? "s" : "")",
                detail: milestone.days >= 7 ? "\(milestone.days / 7) semaine\(milestone.days >= 14 ? "s" : "") sans pari." : "Chaque jour compte."
            ))
        }

        return RecoverySnapshot(
            summary: stats.summary(bets: betValues, urges: urgeValues, start: start, now: now),
            longestStreak: stats.longestStreak(bets: betValues, start: start, now: now),
            urgesTotal: urges.count,
            weeklyLimit: (plan?.mode == .reduce && (plan?.weeklyLimit ?? 0) > 0) ? plan?.weeklyLimit : nil,
            betSpendingThisWeek: stats.betsThisWeek(betValues, now: now),
            events: events.sorted { $0.date > $1.date }
        )
    }
}

/// Bilan Recovery partageable avec une personne de confiance. Aucun détail financier hors paris.
struct RecoveryReportBuilder {
    var calendar: Calendar = .rise

    func text(snapshot: RecoverySnapshot, plan: RecoveryPlan?, userName: String, currency: Currency, now: Date = .now) -> String {
        let locale = Locale(identifier: "fr_FR")
        let summary = snapshot.summary
        var lines: [String] = []
        lines.append("Bilan RISE · Recovery")
        lines.append(now.formatted(.dateTime.day().month(.wide).year().locale(locale)))
        lines.append("")
        if !userName.isEmpty { lines.append("\(userName) partage avec toi son parcours de réduction des paris sportifs.") }
        if let plan {
            lines.append("Objectif : \(plan.mode.label.lowercased()), depuis le \(plan.startDate.formatted(.dateTime.day().month(.wide).year().locale(locale))).")
        }
        lines.append("")
        lines.append("• Jours sans pari : \(summary.daysWithoutBet)")
        lines.append("• Plus longue série : \(snapshot.longestStreak) jours")
        lines.append("• Envies surmontées : \(summary.urgesOvercome) sur \(snapshot.urgesTotal)")
        lines.append("• Argent gardé : \(MoneyFormatter.string(summary.avoidedAmount, currency: currency))")
        lines.append("• Mises ce mois-ci : \(MoneyFormatter.string(summary.betSpendingThisMonth, currency: currency)) (mois dernier : \(MoneyFormatter.string(summary.betSpendingLastMonth, currency: currency)))")
        if let plan, !plan.personalGoals.isEmpty {
            lines.append("")
            lines.append("Mes objectifs personnels : \(plan.personalGoals)")
        }
        lines.append("")
        lines.append("Ton soutien compte. Un message d'encouragement fait souvent la différence.")
        lines.append("")
        lines.append("RISE · Your money. Your habits. Your future.")
        return lines.joined(separator: "\n")
    }
}
