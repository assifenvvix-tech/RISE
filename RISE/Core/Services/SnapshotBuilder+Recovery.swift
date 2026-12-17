import Foundation

extension SnapshotBuilder {
    func recovery(entries: [LedgerEntry], urges allUrges: [UrgeLog], plan: RecoveryPlan?, now: Date = .now) -> RecoverySnapshot {
        let betValues = bets(from: entries, plan: plan, urges: allUrges)
        let urges = self.urges(allUrges, for: plan)
        let urgeValues = urges.map(\.value)
        let addiction = plan?.addiction ?? .sportsBetting
        guard let start = recoveryStart(plan: plan, bets: betValues, urges: urgeValues) else {
            var empty = RecoverySnapshot.empty
            empty.addiction = addiction
            empty.name = plan?.displayName ?? addiction.label
            return empty
        }
        let stats = RecoveryStatsService(calendar: calendar)
        let currency = Currency.with(code: UserDefaults.standard.string(forKey: SettingsKey.currencyCode) ?? Currency.default.code)

        var events: [RecoveryEvent] = []
        for urge in urges {
            if urge.outcome == .bet, let plan, !plan.addiction.isFinancial {
                events.append(RecoveryEvent(id: urge.uuid, date: urge.date, kind: .bet, title: "Reprise du parcours",
                                            detail: "\(plan.addiction.gaveInLabel). Le compteur repart, ta meilleure série reste."))
            }
            if urge.outcome == .resisted {
                var detail = urge.alternative.isEmpty ? "Tu as laissé passer l'envie." : "\(urge.alternative)."
                if urge.avoidedAmount > 0 { detail += " \(MoneyFormatter.string(urge.avoidedAmount, currency: currency)) gardés." }
                events.append(RecoveryEvent(id: urge.uuid, date: urge.date, kind: .urgeOvercome, title: "Envie surmontée", detail: detail))
            }
        }
        let planCategoryID = plan?.category?.uuid
        let tracksMoney = plan?.addiction.isFinancial ?? true
        for entry in entries where tracksMoney && entry.kind == .expense
            && (planCategoryID.map { entry.category?.uuid == $0 } ?? (entry.category?.role == .betting)) {
            events.append(RecoveryEvent(
                id: entry.uuid, date: entry.date, kind: .bet, title: "Reprise du parcours",
                detail: "\(addiction == .sportsBetting || addiction == .gambling ? "Une mise" : "Une dépense") de \(MoneyFormatter.string(entry.amount, currency: currency)). Le compteur repart, tes progrès restent."
            ))
        }
        for milestone in stats.reachedMilestones(bets: betValues, start: start, now: now) where milestone.days > 0 {
            events.append(RecoveryEvent(
                id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", milestone.days)) ?? UUID(),
                date: milestone.date, kind: .milestone,
                title: "Palier atteint : \(milestone.days) jour\(milestone.days > 1 ? "s" : "")",
                detail: milestone.days >= 7 ? "\(milestone.days / 7) semaine\(milestone.days >= 14 ? "s" : "") : \(addiction.withoutLabel.lowercased())." : "Chaque jour compte."
            ))
        }

        var summary = stats.summary(bets: betValues, urges: urgeValues, start: start, now: now)
        summary.addiction = addiction
        summary.name = plan?.displayName ?? addiction.label
        return RecoverySnapshot(
            addiction: addiction,
            name: plan?.displayName ?? addiction.label,
            monthlyCost: plan?.monthlyCost ?? 0,
            pastSpending: plan?.estimatedPastSpending ?? 0,
            summary: summary,
            longestStreak: stats.longestStreak(bets: betValues, start: start, now: now),
            urgesTotal: urges.count,
            weeklyLimit: (plan?.mode == .reduce && (plan?.weeklyLimit ?? 0) > 0) ? plan?.weeklyLimit : nil,
            betSpendingThisWeek: stats.betsThisWeek(betValues, now: now),
            events: events.sorted { $0.date > $1.date }
        )
    }
}

/// Bilan Recovery partageable avec une personne de confiance. Aucun détail financier hors de l'habitude suivie.
struct RecoveryReportBuilder {
    var calendar: Calendar = .rise

    func text(snapshot: RecoverySnapshot, plan: RecoveryPlan?, userName: String, currency: Currency, now: Date = .now) -> String {
        let locale = Locale(identifier: "fr_FR")
        let summary = snapshot.summary
        var lines: [String] = []
        lines.append("Bilan RISE · Recovery")
        lines.append(now.formatted(.dateTime.day().month(.wide).year().locale(locale)))
        lines.append("")
        let habit = snapshot.name.lowercased()
        if !userName.isEmpty { lines.append("\(userName) partage avec toi son parcours pour se libérer d'une habitude : \(habit).") }
        if let plan {
            lines.append("Objectif : \(plan.mode.label.lowercased()), depuis le \(plan.startDate.formatted(.dateTime.day().month(.wide).year().locale(locale))).")
        }
        lines.append("")
        lines.append("• Jours \(snapshot.addiction.withoutLabel.lowercased()) : \(summary.daysWithoutBet)")
        lines.append("• Plus longue série : \(snapshot.longestStreak) jours")
        lines.append("• Envies surmontées : \(summary.urgesOvercome) sur \(snapshot.urgesTotal)")
        lines.append("• Argent gardé : \(MoneyFormatter.string(summary.avoidedAmount, currency: currency))")
        lines.append("• \(snapshot.addiction.spendingNoun) ce mois-ci : \(MoneyFormatter.string(summary.betSpendingThisMonth, currency: currency)) (mois dernier : \(MoneyFormatter.string(summary.betSpendingLastMonth, currency: currency)))")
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

extension SnapshotBuilder {
    /// Ce que le coach sait de la situation d'une fiche Recovery.
    func coachContext(plan: RecoveryPlan, snapshot: RecoverySnapshot, entries: [LedgerEntry], urges allUrges: [UrgeLog], goals: [SavingsGoal]) -> CoachContext {
        let urges = self.urges(allUrges, for: plan)
        let stats = RecoveryStatsService(calendar: calendar)
        var moodCounts: [Mood: Int] = [:]
        for urge in urges { moodCounts[urge.mood, default: 0] += 1 }
        let frequentMood = moodCounts.filter { $0.value >= 2 }.max { $0.value == $1.value ? $0.key.rawValue > $1.key.rawValue : $0.value < $1.value }?.key
        let goal = goals.filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }.first { goalSaved($0) < $0.targetAmount }
        let dream = goals.first { $0.isLifeGoal && !$0.isArchived }
        let defaults = UserDefaults.standard
        let history = urges.compactMap { urge in UrgeExercise(rawValue: urge.exerciseRaw).map { ExerciseRecommender.Past(exercise: $0, helped: urge.exerciseHelped) } }
        var helpedScore: [UrgeExercise: Int] = [:]
        for item in history { helpedScore[item.exercise, default: 0] += item.helped }
        let weekAgo = Date.now.addingTimeInterval(-7 * 24 * 3600)
        let thisWeek = urges.filter { $0.date > weekAgo }
        var context = CoachContext(
            addiction: plan.addiction,
            name: plan.displayName,
            mode: plan.mode,
            frequency: plan.frequency,
            monthlyCost: plan.monthlyCost,
            pastSpending: plan.estimatedPastSpending,
            daysWithout: snapshot.summary.daysWithoutBet,
            longestStreak: snapshot.longestStreak,
            nextMilestone: snapshot.summary.nextMilestone,
            urgesTotal: snapshot.urgesTotal,
            urgesOvercome: snapshot.summary.urgesOvercome,
            avoidedAmount: snapshot.summary.avoidedAmount,
            weeklyLimit: snapshot.weeklyLimit,
            spentThisWeek: snapshot.betSpendingThisWeek,
            riskiestSlot: stats.vulnerability(bets: bets(from: entries, plan: plan, urges: urges), urges: urges.map(\.value)).first,
            frequentMood: frequentMood,
            goalName: goal?.name,
            goalRemaining: goal.map { $0.targetAmount - goalSaved($0) }
        )
        context.userName = defaults.string(forKey: SettingsKey.userName) ?? ""
        context.tone = AssistantTone.current
        context.level = plan.level ?? dependencyLevel(plan: plan, entries: entries, urges: allUrges, daysWithout: snapshot.summary.daysWithoutBet)
        context.dreamName = dream?.name
        context.dreamRemaining = dream.map { max($0.targetAmount - goalSaved($0), 0) }
        context.payday = defaults.integer(forKey: SettingsKey.payday)
        context.riskMoment = plan.riskMoment ?? context.riskiestSlot?.dayPart
        context.ifThenPlan = plan.ifThenPlan
        context.replacements = plan.replacementList
        context.helpfulExercises = helpedScore.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map(\.key)
        context.recentTriggers = Array(urges.map(\.trigger).filter { !$0.isEmpty }.prefix(3))
        context.urgesThisWeek = thisWeek.count
        context.relapsesThisWeek = thisWeek.filter { $0.outcome == .bet }.count
        context.partnerName = defaults.string(forKey: SettingsKey.trustedContactName) ?? ""
        context.habitGoal = plan.goalTitle
        return context
    }

    /// Niveau de dépendance actuel d'une habitude (calculé, sans IA).
    func dependencyLevel(plan: RecoveryPlan, entries: [LedgerEntry], urges allUrges: [UrgeLog], daysWithout: Int, now: Date = .now) -> DependencyLevel {
        let urges = self.urges(allUrges, for: plan)
        let input = DependencyAssessor.input(addiction: plan.addiction, frequency: plan.frequency, duration: plan.duration,
                                             urges: urges.map(\.value), bets: bets(from: entries, plan: plan, urges: allUrges),
                                             daysWithout: daysWithout, now: now)
        return DependencyAssessor.level(input)
    }

    /// Bilan de la semaine d'une habitude, avec l'ajustement du plan proposé.
    func weeklyReview(plan: RecoveryPlan, snapshot: RecoverySnapshot, entries: [LedgerEntry], urges allUrges: [UrgeLog], hasPartner: Bool, now: Date = .now) -> WeeklyReview {
        let urges = self.urges(allUrges, for: plan)
        let level = plan.level ?? dependencyLevel(plan: plan, entries: entries, urges: allUrges, daysWithout: snapshot.summary.daysWithoutBet, now: now)
        let input = DependencyAssessor.input(addiction: plan.addiction, frequency: plan.frequency, duration: plan.duration,
                                             urges: urges.map(\.value), bets: bets(from: entries, plan: plan, urges: allUrges),
                                             daysWithout: snapshot.summary.daysWithoutBet, now: now)
        let history = urges.compactMap { urge in UrgeExercise(rawValue: urge.exerciseRaw).map { ExerciseRecommender.Past(exercise: $0, helped: urge.exerciseHelped) } }
        return WeeklyReview.make(level: level, previous: plan.previousLevel, urges: urges.map(\.value), relapses: input.relapsesLast7Days,
                                 exercises: history, mode: plan.mode, weeklyLimit: plan.weeklyLimit, spentThisWeek: snapshot.betSpendingThisWeek,
                                 hasPartner: hasPartner, ifThenPlan: plan.ifThenPlan, now: now)
    }

    /// Bilan du soir : toutes habitudes confondues.
    func nightly(entries: [LedgerEntry], urges: [UrgeLog], spendingUrges: [SpendingUrge], streakDays: Int, now: Date = .now) -> NightlySummary {
        NightlySummary.make(
            entries: entries.map(\.value), urges: urges.map(\.value),
            spending: spendingUrges.map { (date: $0.decidedAt ?? $0.date, renounced: $0.outcome == .renounced, amount: $0.amount) },
            streakDays: streakDays, calendar: calendar, now: now
        )
    }
}
